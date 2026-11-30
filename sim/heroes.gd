## Hero progression: levels and XP, skill points, stat growth, death and
## revive at an altar, and the per-player hero limit. A hero on the field is an
## ordinary unit entity (tag "hero"); its progress lives in a HeroRecord that
## outlives the entity, so a revived hero comes back at the same level with the
## same skills. Deterministic: records are kept in creation order.
extends "heroes/heroes_roster.gd"

## Called by abilities.on_spawn for every new hero entity.
func attach(e: Entity) -> HeroRecord:
	var r := _reviving
	if r == null:
		r = HeroRecord.new()
		r.player = e.owner
		r.type_id = (world.data.heroes[e.type_id] as GameData.HeroDef).id
		records.append(r)
	r.entity_id = e.id
	r.dead = false
	# Level 1 unlocks (element affinity) are owned from the start.
	_sync_grants(e, r)
	e.hp = max_hp(e)
	return r


func add_xp(e: Entity, amount: int) -> void:
	var r := record_of(e)
	if r == null or amount <= 0:
		return
	var h := def_of(r)
	if r.level >= level_cap(h):
		return
	r.xp += amount
	world._event("hero_xp", {"id": e.id, "player": e.owner, "amount": amount, "xp": r.xp})
	while r.level < level_cap(h) and r.xp >= h.xp_for_level(r.level + 1):
		var old_hp := max_hp(e)
		var old_mana := max_mana(e)
		r.level += 1
		r.points += 1
		var form_name := _evolve(e, r)
		_sync_grants(e, r)
		# Growth is added to current values, so a level-up mid-fight helps.
		e.hp += max_hp(e) - old_hp
		if e.ability_state != null:
			e.ability_state.mana_milli += (max_mana(e) - old_mana) * 1000
		var unlocked: Array[Dictionary] = []
		if not form_name.is_empty():
			unlocked.append({"kind": "form", "name": form_name})
		for u: Dictionary in h.unlocks:
			if u["level"] == r.level:
				unlocked.append({"kind": u["kind"], "name": unlock_name(u)})
		world._event("hero_level_up", {"id": e.id, "player": e.owner, "level": r.level, "points": r.points,
			"unlocks": unlocked})


## XP for a death: shared evenly by the killer's heroes within their XP radius
## of the victim. Buildings and own units give nothing; creeps give the
## hero's creep percentage.
func on_death(victim: Entity, killer_owner: int) -> void:
	if victim.kind != Entity.Kind.UNIT:
		return
	var r := record_of(victim)
	if r != null:
		r.dead = true
		r.entity_id = -1
		world._event("hero_died", {"player": r.player, "hero": r.type_id, "level": r.level})
	if killer_owner < 0 or world.allied(killer_owner, victim.owner):
		return
	var takers: Array[Entity] = []
	for e: Entity in world.entities():
		if e.alive and e.owner == killer_owner and is_hero(e) and not e.hidden:
			var h: GameData.HeroDef = world.data.heroes[e.type_id]
			if Fixed.dist(e.position, victim.position) <= h.xp_radius:
				takers.append(e)
	if takers.is_empty():
		return
	var vd: GameData.UnitDef = world.data.units[victim.type_id]
	var victim_level: int = r.level if r != null else vd.level
	for e in takers:
		var h: GameData.HeroDef = world.data.heroes[e.type_id]
		var amount := 0
		if r != null:
			amount = h.xp_hero_per_level * r.level
		else:
			amount = vd.xp_bounty if vd.xp_bounty >= 0 else h.xp_unit_base + h.xp_unit_per_tier * (vd.tier - 1)
		if victim.owner < 0:
			amount = amount * h.xp_creep_pct / 100
		amount = amount * xp_scale_pct(h, level_of(e), victim_level) / 100
		add_xp(e, amount / takers.size())


## Percent of kill XP a hero of `hero_level` gets for a victim of
## `victim_level`: full at or below the victim's level, then minus
## xp_falloff_pct per level above it, never under xp_min_pct.
static func xp_scale_pct(h: GameData.HeroDef, hero_level: int, victim_level: int) -> int:
	var above := maxi(0, hero_level - victim_level)
	return clampi(100 - h.xp_falloff_pct * above, mini(h.xp_min_pct, 100), 100)


# --- Revive ---

func revive_ticks(r: HeroRecord) -> int:
	var h := def_of(r)
	var cut := 0
	for u in _reached(r, "revive"):
		cut += u["time_percent"]
	var t: int = (h.revive_ticks + h.revive_per_level_ticks * (r.level - 1)) * clampi(100 + cut, 10, 100) / 100
	return maxi(1, t * clampi(100 + world.research_sys.player_mods(r.player, "revive").x, 10, 100) / 100)


func _dead_record(player: int, hero_type: String) -> HeroRecord:
	for r in records:
		if r.player == player and r.type_id == hero_type and r.dead and r.altar_id < 0:
			return r
	return null


func apply_revive(cmd) -> void:
	var altar: Entity = world.get_entity(cmd.target_id)
	var r := _dead_record(cmd.player, cmd.type_id)
	if altar == null or altar.kind != Entity.Kind.BUILDING or altar.owner != cmd.player or altar.constructing \
			or not ((world.data.buildings[altar.type_id] as GameData.BuildingDef).has_tag(GameData.TAG_ALTAR)
				or (world.data.buildings[altar.type_id] as GameData.BuildingDef).base_tier > 0):
		world._reject(cmd, "revive at your finished altar")
	elif r == null:
		world._reject(cmd, "no dead hero to revive")
	elif not world.data.buildings[altar.type_id].produces.has(r.type_id) and not def_of(r).mercenary:
		# Mercenaries revive at any own altar (WC3); faction heroes at theirs.
		world._reject(cmd, "this altar cannot revive that hero")
	elif not world._can_afford(cmd.player, revive_cost(r)):
		world._reject(cmd, "not enough resources")
	else:
		r.revive_paid = revive_cost(r)
		world._pay(cmd.player, r.revive_paid)
		r.altar_id = altar.id
		r.revive_left = revive_ticks(r)
		world._event("hero_revive_started", {"player": r.player, "hero": r.type_id, "altar": altar.id,
			"ticks": r.revive_left})


func tick() -> void:
	_speed_up_mutations()
	for r in records:
		if not r.dead or r.altar_id < 0:
			continue
		var altar: Entity = world.get_entity(r.altar_id)
		if altar == null:
			world.add_resources(r.player, r.revive_paid)
			r.altar_id = -1
			world._event("hero_revive_cancelled", {"player": r.player, "hero": r.type_id})
			continue
		r.revive_left -= 1
		if r.revive_left > 0:
			continue
		_reviving = r
		var e: Entity = world.spawn_unit(form_type(r), r.player, world._exit_point(altar))
		_reviving = null
		r.altar_id = -1
		r.revive_paid = {}
		world._event("hero_revived", {"id": e.id, "player": r.player, "hero": r.type_id, "level": r.level})


## Mutation-speed unlocks: a worker mutating inside an own building within
## the hero's radius banks the percent each tick and loses an extra tick of
## mutation time per 100 banked. The strongest nearby hero counts (no
## stacking); integer math, id order.
func _speed_up_mutations() -> void:
	var auras: Array = []
	for r in records:
		if r.dead:
			continue
		var e: Entity = world.get_entity(r.entity_id)
		if e == null:
			continue
		for u in _reached(r, "mutation_speed"):
			auras.append([r.player, e.position, u["radius"], u["percent"]])
	if auras.is_empty() and _mutation_acc.is_empty():
		return
	var kept := {}
	for e: Entity in world.entities():
		if not e.alive or not e.mutating:
			continue
		var best := 0
		for a: Array in auras:
			if a[0] == e.owner and Fixed.dist(a[1], e.position) <= a[2]:
				best = maxi(best, a[3])
		if best <= 0:
			continue
		var acc: int = int(_mutation_acc.get(e.id, 0)) + best
		var extra := acc / 100
		if extra > 0 and e.timer > 1:
			e.timer = maxi(1, e.timer - extra)
		kept[e.id] = acc - extra * 100
	_mutation_acc = kept


func hash_into(h) -> void:
	h.add_int(records.size())
	for r in records:
		r.hash_into(h)
	var hk := hires.keys()
	hk.sort()
	for k: int in hk:
		h.add_int(k)
		h.add_int(hires[k])
	var keys := _mutation_acc.keys()
	keys.sort()
	for k: int in keys:
		h.add_int(k)
		h.add_int(_mutation_acc[k])
