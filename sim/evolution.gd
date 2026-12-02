## Evolution on top of mutation: what each step gives a unit for good.
##
## Every mutation building grants traits (data/evolution/traits.json) and one
## aspect, an element (aspects.json; a building offering two is a fork and the
## player picks). The unit keeps an EvoRecord (buildings visited, trait ranks,
## aspect points) that is copied onto whatever it becomes next, so the path
## matters. Revisiting a building ranks up only traits with max_rank > 1 and
## adds no aspect point. Visiting N distinct buildings reaches set bonuses;
## visiting all of them (and holding the required aspects) unlocks the super
## form's ascension.
##
## Stats reach combat through Heroes.stats, the derived-stat path hero levels
## and items use. Elements change basic-attack damage through the element
## matrix (element_matrix.json) and fire named hooks (water extinguishing
## fire). Everything is integer math over sorted ids: deterministic.
extends "evolution/evolution_base.gd"

## Puts a record on a (new or infused) unit: abilities at rank 1, autocast
## defaults, HP ratio kept by the caller.
func attach(e: Entity, rec: EvoRecord) -> void:
	e.evolution = rec
	var b := bonus_of(e)
	var s = world.abilities._state(e)
	for ab in b.abilities:
		if s.level_of(ab) <= 0:
			s.levels[ab] = 1
			var a: GameData.AbilityDef = world.data.abilities.get(ab)
			if a != null and a.autocast and not s.autocast.has(ab):
				s.autocast.append(ab)
	world.abilities.on_abilities_changed(e)


# --- Experience (combat earns the right to evolve) ---

## Counts this tick's events into the units' experience: landed hits and
## damage (attacker and target), kills, healing done; a hit after a quiet
## spell starts a new battle. World.step calls this once per tick.
func count(events: Array[Dictionary]) -> void:
	var w = world
	for ev: Dictionary in events:
		match ev["type"]:
			"damaged":
				var amount: int = ev["amount"]
				var a: Entity = w._by_id.get(ev["attacker"])
				if a != null and a.evo_xp != null:
					if not ev["splash"]:
						a.evo_xp.hits += 1
					a.evo_xp.damage_dealt += amount
					a.evo_xp.touch_combat(w.tick)
				var t: Entity = w._by_id.get(ev["id"])
				if t != null and t.evo_xp != null:
					t.evo_xp.damage_taken += amount
					t.evo_xp.touch_combat(w.tick)
			"died":
				var k: Entity = w._by_id.get(ev["killer"])
				if k != null and k.evo_xp != null and ev["kind"] == Entity.Kind.UNIT:
					k.evo_xp.kills += 1
			"healed":
				var src: Entity = w._by_id.get(ev.get("source", -1))
				if src != null and src.evo_xp != null:
					src.evo_xp.heals_done += int(ev["amount"])


## Experience `m` asks of `u` (stat -> amount; empty = none). Infusions ask
## each trait's block times the rank it would reach.
func experience_need(u: Entity, m: GameData.MutationDef) -> Dictionary:
	var need := {}
	if m.kind == GameData.MUTATION_INFUSE:
		for t in world.data.traits_of_building(m.building):
			if t.experience == null:
				continue
			var next := (u.evolution.rank_of(t.id) if u.evolution != null else 0) + 1
			if next > t.max_rank:
				continue
			for s in EvoExperience.STATS:
				var n: int = t.experience.need(s) * next
				if n > int(need.get(s, 0)):
					need[s] = n
	elif m.experience != null:
		for s in EvoExperience.STATS:
			if m.experience.need(s) > 0:
				need[s] = m.experience.need(s)
	return need


## Progress rows for the centre panel and tree view:
## [{"stat", "label", "have", "need", "done"}] in EvoExperience.STATS order.
## time_alive is in seconds here.
func experience_progress(u: Entity, m: GameData.MutationDef) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var need := experience_need(u, m)
	for s in EvoExperience.STATS:
		if not need.has(s):
			continue
		var have: int = u.evo_xp.value(s, world.tick) if u.evo_xp != null else 0
		var n: int = need[s]
		if s == "time_alive":
			have /= Fixed.TICK_RATE
			n /= Fixed.TICK_RATE
		out.append({"stat": s, "label": EXP_LABELS[s], "have": mini(have, n), "need": n, "done": have >= n})
	return out


## "" when `u` has earned `m`, else "Hits 6/10, Kills 1/2".
func experience_error(u: Entity, m: GameData.MutationDef) -> String:
	var missing: Array[String] = []
	for row in experience_progress(u, m):
		if not row["done"]:
			missing.append("%s %d/%d" % [row["label"], row["have"], row["need"]])
	return ", ".join(missing)


## Steps `u` could take right now in buildings its owner has (for the
## "Ready to evolve" glow): mutation ids with every requirement met.
func ready_steps(u: Entity) -> Array[String]:
	var out: Array[String] = []
	if u == null or not u.is_unit() or u.mutating:
		return out
	var rules = world.mutation_rules
	var seen := {}
	for b: Entity in world.entities():
		if b.kind != Entity.Kind.BUILDING or b.owner != u.owner or b.constructing or seen.has(b.type_id):
			continue
		seen[b.type_id] = true
		for m in rules.steps_at(u, b):
			if rules.order_error(u, b, m).is_empty() and not out.has(m.id):
				out.append(m.id)
	out.sort()
	return out


# --- Combat hooks ---

## Percent of a basic attack's damage `attacker` deals to `target` from
## elements (matrix, combo overrides) and the target's resistances.
func damage_percent(attacker: Entity, target: Entity, damage_type: String) -> int:
	var tb := bonus_of(target) if target != null and target.is_unit() else null
	var ab := bonus_of(attacker) if attacker != null else null
	if tb == null and ab == null:
		return 100
	var ae := ab.element if ab != null else ""
	var te := tb.element if tb != null else ""
	var pct: int = world.data.element_percent(ae, te)
	if tb != null and tb.combo != null and tb.combo.takes.has(ae):
		pct = tb.combo.takes[ae]
	elif ab != null and ab.combo != null and ab.combo.deals.has(te):
		pct = ab.combo.deals[te]
	if tb != null and tb.resist.has(damage_type):
		pct = pct * int(tb.resist[damage_type]) / 100
	return pct


## Percent of damage over time `e` takes (Earth resists dots).
func dot_percent(e: Entity) -> int:
	var b := bonus_of(e)
	return int(b.resist.get("dot", 100)) if b != null else 100


## Element hooks after a landed basic attack: cleanse, ability lock, an
## applied ability (melt), and an "element_hook" event for the VFX.
func on_hit(attacker: Entity, target: Entity) -> void:
	if attacker == null or target == null or not target.alive or not target.is_unit():
		return
	var ae := element_of(attacker)
	var te := element_of(target)
	if ae.is_empty() or te.is_empty():
		return
	for h in world.data.element_hooks:
		if h.attacker != ae or h.target != te:
			continue
		if not h.cleanse.is_empty() and target.ability_state != null:
			var gone := _aspect_abilities(h.cleanse)
			var kept: Array = []
			for buff in target.ability_state.buffs:
				if not gone.has(buff.ability_id):
					kept.append(buff)
			target.ability_state.buffs.assign(kept)
		if not h.lock.is_empty() and h.lock_ticks > 0:
			var s = world.abilities._state(target)
			for ab in _aspect_abilities(h.lock):
				if world.abilities.abilities_of(target).has(ab):
					s.cooldowns[ab] = maxi(int(s.cooldowns.get(ab, 0)), h.lock_ticks)
		if not h.apply_ability.is_empty():
			world.abilities.apply_from(attacker, h.apply_ability, target)
		world._event("element_hook", {"hook": h.id, "attacker": attacker.id, "id": target.id,
			"vfx": h.vfx})


## Ability ids belonging to the given aspects (and combos made with them).
func _aspect_abilities(aspect_ids: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for a in aspect_ids:
		var ad: GameData.AspectDef = world.data.aspects.get(a)
		if ad != null:
			out.append_array(ad.abilities)
	return out


# --- Internals ---
