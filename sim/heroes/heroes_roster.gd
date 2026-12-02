## Heroes, third layer (extends heroes_skills.gd): learning, faction hero
## limits, training, summoning and hiring, and the hero list.
extends "heroes_skills.gd"

## Hero level needed to learn the next rank of `ability_id` (WC3: ranks at
## levels 1/3/5, the ultimate at 6; both numbers come from data).
func required_level(r: HeroRecord, ability_id: String) -> int:
	var h := def_of(r)
	var rank: int = r.learned.get(ability_id, 0)
	var a: GameData.AbilityDef = world.data.abilities[ability_id]
	if a.ultimate:
		return h.ultimate_level + h.ability_level_step * rank
	return 1 + h.ability_level_step * rank


func learn_error(e: Entity, ability_id: String) -> String:
	var r := record_of(e)
	if r == null:
		return "only heroes learn abilities"
	var h := def_of(r)
	var ci := _choice_index(r, ability_id)
	if ci >= 0:
		if r.level < h.unlocks[ci]["level"]:
			return "unlocks at level %d" % h.unlocks[ci]["level"]
		if r.choices.has(ci):
			return "already chosen"
		return ""
	if not h.abilities.has(ability_id):
		return "this hero has no such ability"
	if r.points <= 0:
		return "no skill points"
	var a: GameData.AbilityDef = world.data.abilities[ability_id]
	if int(r.learned.get(ability_id, 0)) >= a.max_level:
		return "already at max rank"
	if r.level < required_level(r, ability_id):
		return "requires hero level %d" % required_level(r, ability_id)
	return ""


## Aura rank follows the hero level (1, then +1 every ability_level_step).
func aura_level(e: Entity) -> int:
	var r := record_of(e)
	if r == null:
		return 1
	var h := def_of(r)
	var a: GameData.AbilityDef = world.data.abilities.get(h.aura)
	var lvl := 1 + (r.level - 1) / h.ability_level_step
	return mini(lvl, a.max_level) if a != null else lvl


# --- Training limit, tier gating, one of each ---

## The player's faction: that of their oldest non-neutral building, else of
## their oldest unit ("" if none). Mercenaries ask this, not their own faction.
func player_faction(player: int) -> String:
	var unit_faction := ""
	for e: Entity in world.entities():
		if not e.alive or e.owner != player:
			continue
		if e.kind == Entity.Kind.BUILDING:
			var bf: String = (world.data.buildings[e.type_id] as GameData.BuildingDef).faction
			if bf != "neutral" and world.data.factions.has(bf):
				return bf
		elif e.kind == Entity.Kind.UNIT and unit_faction.is_empty():
			var uf: String = (world.data.units[e.type_id] as GameData.UnitDef).faction
			if world.data.factions.has(uf):
				unit_faction = uf
	return unit_faction


func _faction_def(player: int, hero_type: String) -> GameData.FactionDef:
	var f: GameData.FactionDef = world.data.factions.get(player_faction(player))
	if f == null:
		var h: GameData.HeroDef = world.data.heroes.get(hero_type)
		if h != null:
			f = world.data.factions.get(h.faction)
	return f


## Hero limit for `player`: the faction's max_heroes (1 without a faction),
## capped by the match's hero_limit, or none when heroes are off.
func max_heroes(player: int, hero_type: String) -> int:
	if not world.rules.heroes_allowed:
		return 0
	var f := _faction_def(player, hero_type)
	return mini(f.max_heroes if f != null else 1, world.rules.hero_limit)


## Tier needed to start the player's next hero (slot = heroes already owned).
func tier_for_slot(player: int, hero_type: String, slot: int) -> int:
	var f := _faction_def(player, hero_type)
	var tiers: Array[int] = f.hero_tiers if f != null else ([1, 2, 3] as Array[int])
	if tiers.is_empty():
		return 1
	return tiers[mini(slot, tiers.size() - 1)]


## Hero ids the player owns (alive, dead, reviving) or has queued anywhere.
func owned_types(player: int) -> Array[String]:
	var out: Array[String] = []
	for r in heroes_of(player):
		out.append(r.type_id)
	for e: Entity in world.entities():
		if e.alive and e.owner == player and e.kind == Entity.Kind.BUILDING:
			for u in e.production:
				if world.data.heroes.has(u):
					out.append(u)
	return out


## Why `player` may not start `unit_type`, or "" (non-heroes always pass).
## Counts living, dead and queued heroes, as WC3 does; one of each hero;
## the k-th hero needs a finished building of the faction's hero_tiers[k-1].
## train_error at a given building: a main base summons only the first hero;
## the second (base tier 2) comes from the hero building.
func summon_error(player: int, building: Entity, unit_type: String) -> String:
	var why := train_error(player, unit_type)
	if not why.is_empty() or building == null or not world.data.heroes.has(unit_type):
		return why
	if (world.data.buildings[building.type_id] as GameData.BuildingDef).base_tier > 0 and not owned_types(player).is_empty():
		return "summon your second hero at the hero building"
	return ""


func train_error(player: int, unit_type: String) -> String:
	if not world.data.heroes.has(unit_type):
		return ""
	var owned := owned_types(player)
	if owned.size() >= max_heroes(player, unit_type):
		return "hero limit reached"
	if owned.has(unit_type):
		return "you already have this hero"
	var need := tier_for_slot(player, unit_type, owned.size())
	# Tier 1 is any start: a player always may own a first hero; the next
	# needs the main base at that tier (base upgrade in place).
	if need > 1 and world.base_tier(player) < need:
		return "requires base tier %d" % need
	return ""


# --- Provider functions for the hero avatar column (Agent I) ---

## The player's heroes in summon order, one dictionary each: {"hero" type id,
## "name", "entity_id" (-1 while dead), "level", "xp", "xp_next" (-1 at max),
## "points", "dead", "reviving", "revive_left" (ticks), "revive_cost",
## "form" (unit type id of the current form), "hotkey" ("F1".. or ""),
## "mercenary", "allied"}. Read-only snapshot; rebuild it after each step.
func hero_list(player: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var rs := heroes_of(player)
	for i in rs.size():
		var r := rs[i]
		var h := def_of(r)
		out.append({"hero": r.type_id, "name": (world.data.units[r.type_id] as GameData.UnitDef).name,
			"entity_id": r.entity_id, "level": r.level, "xp": r.xp, "xp_next": xp_to_next(r),
			"points": r.points, "dead": r.dead, "reviving": r.altar_id >= 0, "revive_left": r.revive_left,
			"revive_cost": revive_cost(r), "form": form_type(r),
			"hotkey": HERO_HOTKEYS[i] if i < HERO_HOTKEYS.size() else "",
			"mercenary": h.mercenary, "allied": h.allied})
	return out


## What an altar or tavern offers `player` (default: the building's owner):
## one dictionary per hero in data order: {"hero", "name", "cost",
## "build_time" (ticks; 0 = instant hire), "available", "reason" (why not, or
## ""), "tier" (tier the next hero slot needs), "mercenary"}.
func hero_choices(building: Entity, player: int = -2) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if building == null or building.kind != Entity.Kind.BUILDING:
		return out
	var who := building.owner if player == -2 else player
	var bd: GameData.BuildingDef = world.data.buildings[building.type_id]
	var slot := owned_types(who).size()
	for hid in bd.produces:
		if not world.data.heroes.has(hid):
			continue
		var ud: GameData.UnitDef = world.data.units[hid]
		var reason := hire_error(who, building, hid) if bd.is_tavern() else summon_error(who, building, hid)
		if reason.is_empty() and not world._can_afford(who, ud.cost):
			reason = "not enough resources"
		out.append({"hero": hid, "name": ud.name, "cost": ud.cost,
			"build_time": 0 if bd.is_tavern() else ud.build_ticks, "available": reason.is_empty(),
			"reason": reason, "tier": tier_for_slot(who, hid, slot),
			"mercenary": (world.data.heroes[hid] as GameData.HeroDef).mercenary})
	return out


# --- Mercenary tavern ---

## Why `player` may not hire `hero_type` at `tavern`, or "" (cost aside).
func hire_error(player: int, tavern: Entity, hero_type: String) -> String:
	if tavern == null or tavern.kind != Entity.Kind.BUILDING:
		return "not a tavern"
	var bd: GameData.BuildingDef = world.data.buildings[tavern.type_id]
	if not bd.is_tavern():
		return "not a tavern"
	if not bd.produces.has(hero_type) or not world.data.heroes.has(hero_type):
		return "this tavern does not offer that hero"
	if int(hires.get(player, 0)) >= bd.tavern_hires:
		return "mercenary already hired"
	var near := false
	for e: Entity in world.entities():
		if e.alive and e.owner == player and e.kind == Entity.Kind.UNIT and not e.hidden \
				and Fixed.dist(e.position, tavern.position) <= bd.tavern_radius + tavern.radius:
			near = true
			break
	if not near:
		return "a unit of yours must stand near the tavern"
	return train_error(player, hero_type)


## Hires a mercenary: pays and spawns it at the tavern at once.
func apply_hire(cmd) -> void:
	var tavern: Entity = world.get_entity(cmd.target_id)
	var reason := hire_error(cmd.player, tavern, cmd.type_id)
	if reason.is_empty() and not world._can_afford(cmd.player, world.data.units[cmd.type_id].cost):
		reason = "not enough resources"
	if not reason.is_empty():
		world._reject(cmd, reason)
		return
	var ud: GameData.UnitDef = world.data.units[cmd.type_id]
	world._pay(cmd.player, ud.cost)
	hires[cmd.player] = int(hires.get(cmd.player, 0)) + 1
	var e: Entity = world.spawn_unit(cmd.type_id, cmd.player, world._exit_point(tavern, ud.radius, ud.air))
	world._event("hero_hired", {"id": e.id, "player": cmd.player, "hero": cmd.type_id, "tavern": tavern.id})


# --- Lifecycle ---

func learn(e: Entity, ability_id: String) -> void:
	var r := record_of(e)
	var ci := _choice_index(r, ability_id)
	if ci >= 0:
		# A choice is free and final: the other option stays locked out.
		r.choices[ci] = ability_id
	else:
		r.points -= 1
	r.learned[ability_id] = int(r.learned.get(ability_id, 0)) + 1
	e.ability_state.levels[ability_id] = r.learned[ability_id]
	world._event("ability_learned", {"id": e.id, "player": e.owner, "ability": ability_id,
		"level": r.learned[ability_id]})


func revive_cost(r: HeroRecord) -> Dictionary:
	var h := def_of(r)
	var pct := h.revive_cost_pct + h.revive_cost_per_level_pct * (r.level - 1)
	var cut := 0
	for u in _reached(r, "revive"):
		cut += u["cost_percent"]
	pct = pct * clampi(100 + cut, 10, 100) / 100
	# Hero Recall research (stat "revive") makes every revive cheaper and faster.
	pct = pct * clampi(100 + world.research_sys.player_mods(r.player, "revive").x, 10, 100) / 100
	var out := {}
	var cost: Dictionary = world.data.units[r.type_id].cost
	for k: String in cost:
		out[k] = cost[k] * pct / 100
	return out
