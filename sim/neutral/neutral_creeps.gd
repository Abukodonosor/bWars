## Neutral camps, second layer (extends neutral_base.gd): queries, sleep and
## night, mercenary hiring, and the per-creep fight / return update.
extends "neutral_base.gd"

func is_raider(e: Entity) -> bool:
	return raids.is_raider(e)


func is_creep(e: Entity) -> bool:
	return e != null and _creeps.has(e.id)


func camp_of(e: Entity) -> int:
	var c: Creep = _creeps.get(e.id) if e != null else null
	return c.camp_id if c != null else -1


func creep_state(e: Entity) -> int:
	var c: Creep = _creeps.get(e.id) if e != null else null
	return c.state if c != null else -1


## Camps for the UI, ascending id: {id, name, pos (fixed), difficulty,
## hero_level, alive, respawn_left (ticks), aggro, leash, fighting}.
func camps() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in _camp_ids:
		var c: Camp = _camps[id]
		out.append({"id": c.id, "name": c.name, "pos": c.center, "difficulty": c.difficulty,
			"hero_level": c.hero_level, "alive": c.members.size(), "respawn_left": c.respawn_left,
			"aggro": c.aggro, "leash": c.leash, "fighting": c.target >= 0})
	return out


## Obstacles and caches are fought only on an explicit order (WC3 trees);
## spawner structures are fair game for auto-acquire like any creep.
func only_on_order(e: Entity) -> bool:
	if e.kind != Entity.Kind.BUILDING or not _structs.has(e.id):
		return false
	return not (world.data.buildings[e.type_id] as GameData.BuildingDef).has_tag("spawner")


## Structures for the UI, ascending id: {id, type_id, camp, spawned, next_wave}.
func structures() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var ids: Array = _structs.keys()
	ids.sort()
	for id: int in ids:
		var s: Structure = _structs[id]
		var e: Entity = world.get_entity(id)
		if e != null:
			out.append({"id": id, "type_id": e.type_id, "camp": s.camp_id, "spawned": s.spawned.size(), "next_wave": s.timer})
	return out


## Whether this camp creep is sleeping right now: idle and asleep by the day/
## night clock (world.gd sets e.sleeping from sleeps_at). night_override
## (tests, tools) applies the sleeps_at rule directly instead.
func is_asleep(e: Entity) -> bool:
	var c: Creep = _creeps.get(e.id) if e != null else null
	if c == null or c.state != State.IDLE:
		return false
	if night_override >= 0:
		var phase := (world.data.units[e.type_id] as GameData.UnitDef).sleeps_at
		return not phase.is_empty() and (phase == "night") == (night_override == 1)
	return e.sleeping


func is_night() -> bool:
	if night_override >= 0:
		return night_override == 1
	return world.day_night.is_night()


## Offers of a mercenary building: [{unit, cost, stock, max, restock_left}].
func merc_offers(b: Entity) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if b == null or not _merc.has(b.id):
		return out
	var bd: GameData.BuildingDef = world.data.buildings[b.type_id]
	var slots: Array = _merc[b.id]
	for i in bd.merc_offers.size():
		var o: Dictionary = bd.merc_offers[i]
		out.append({"unit": o["unit"], "cost": o["cost"], "stock": slots[i]["stock"], "max": o["stock"],
			"restock_left": slots[i]["timer"]})
	return out


## Why `player` cannot hire `unit_type` at `b` now, or "".
func hire_error(player: int, b: Entity, unit_type: String) -> String:
	if b == null or not _merc.has(b.id):
		return "not a mercenary camp"
	var i := _offer_index(b, unit_type)
	if i < 0:
		return "this camp does not offer %s" % unit_type
	var o: Dictionary = (world.data.buildings[b.type_id] as GameData.BuildingDef).merc_offers[i]
	if int(_merc[b.id][i]["stock"]) <= 0:
		return "out of stock"
	if not _has_unit_near(player, b):
		return "bring a unit closer to hire"
	if not world._can_afford(player, o["cost"]):
		return "not enough resources"
	if not world.has_supply_for(player, (world.data.units[unit_type] as GameData.UnitDef).supply):
		return "not enough supply"
	return ""


func _offer_index(b: Entity, unit_type: String) -> int:
	var offers: Array[Dictionary] = (world.data.buildings[b.type_id] as GameData.BuildingDef).merc_offers
	for i in offers.size():
		if offers[i]["unit"] == unit_type:
			return i
	return -1


func _has_unit_near(player: int, b: Entity) -> bool:
	var reach: int = (world.data.buildings[b.type_id] as GameData.BuildingDef).merc_radius + b.radius
	for e: Entity in world.entities():
		if e.alive and e.is_unit() and e.owner == player and not e.hidden \
				and Fixed.dist(e.position, b.position) - e.radius <= reach:
			return true
	return false


# --- Commands ---

## TRAIN on a mercenary camp: pay, take one from stock, spawn at the camp.
func hire(cmd, b: Entity) -> void:
	var reason := hire_error(cmd.player, b, cmd.type_id)
	if not reason.is_empty():
		world._reject(cmd, reason)
		return
	var i := _offer_index(b, cmd.type_id)
	var o: Dictionary = (world.data.buildings[b.type_id] as GameData.BuildingDef).merc_offers[i]
	world._pay(cmd.player, o["cost"])
	var slot: Dictionary = _merc[b.id][i]
	slot["stock"] = int(slot["stock"]) - 1
	if int(slot["timer"]) <= 0:
		slot["timer"] = int(o["restock_ticks"])
	var out: Entity = world.spawn_unit(cmd.type_id, cmd.player, world._exit_point(b))
	world._event("hired", {"id": out.id, "unit": cmd.type_id, "building": b.id, "player": cmd.player,
		"cost": o["cost"]})


# --- Per-unit AI (called from World._update_unit) ---

## Runs one tick of creep AI. Returns false for units that are not camp
## creeps, which then use the normal unit update.
func update_creep(u: Entity) -> bool:
	var c: Creep = _creeps.get(u.id)
	if c == null:
		return false
	var camp: Camp = _camps[c.camp_id]
	match c.state:
		State.RETURN:
			_update_return(u, c)
		State.FIGHT:
			_update_fight(u, c, camp)
		_:
			# Back home while camp-mates still fight something in reach: rejoin.
			if camp.target >= 0 and _valid_target(u, world.get_entity(camp.target), camp):
				c.state = State.FIGHT
				_update_fight(u, c, camp)
			# Idle: stand at home. Knocked or pushed away: walk back.
			elif Fixed.dist(u.position, c.home) > HOME_EPSILON:
				world._step_unit(u, c.home, -1)
	return true


func _update_fight(u: Entity, c: Creep, camp: Camp) -> void:
	if Fixed.dist(u.position, camp.center) > camp.leash:
		_start_return(u, c)
		return
	var t: Entity = world.get_entity(c.target)
	if not _valid_target(u, t, camp):
		t = _pick_target(u, camp)
	if t == null:
		if u.speed == 0:
			# Rooted plants have nowhere to walk back to: just stand down.
			c.state = State.IDLE
			c.target = -1
			u.attack_target = -1
		else:
			_start_return(u, c)
		return
	c.target = t.id
	u.attack_target = t.id
	world.combat.fight(u, t)


## A target is worth chasing while it is attackable and inside the leash zone.
func _valid_target(u: Entity, t: Entity, camp: Camp) -> bool:
	if t == null or not world.can_attack(u, t) or Fixed.dist(t.position, camp.center) > camp.leash:
		return false
	if u.speed == 0:
		# Rooted: only what is inside its reach.
		var ud: GameData.UnitDef = world.data.attack_def(u.type_id)
		return ud != null and world.combat.gap(u, t) <= ud.attack_range
	return true


## The camp's target if still valid, else the best enemy the creep can see.
func _pick_target(u: Entity, camp: Camp) -> Entity:
	var t: Entity = world.get_entity(camp.target)
	if _valid_target(u, t, camp):
		return t
	var ud: GameData.UnitDef = world.data.attack_def(u.type_id)
	if ud == null or ud.attack_damage <= 0:
		return null
	t = world.combat.acquire(u, ud)
	return t if _valid_target(u, t, camp) else null


func _start_return(u: Entity, c: Creep) -> void:
	c.state = State.RETURN
	c.target = -1
	u.attack_target = -1
	world.combat.cancel_windup(u)
	world._event("creep_returning", {"id": u.id, "camp": c.camp_id})


func _update_return(u: Entity, c: Creep) -> void:
	var max_hp: int = world.max_hp(u)
	if u.hp < max_hp:
		c.regen_acc += max_hp * RETURN_REGEN_PCT * 1000 / 100 / Fixed.TICK_RATE
		var gain := c.regen_acc / 1000
		c.regen_acc -= gain * 1000
		u.hp = mini(max_hp, u.hp + gain)
	world._step_unit(u, c.home, -1)
	if Fixed.dist(u.position, c.home) <= HOME_EPSILON:
		u.position = c.home
		u.hp = max_hp
		c.regen_acc = 0
		c.state = State.IDLE
		world._event("creep_home", {"id": u.id, "camp": c.camp_id})


# --- Per-tick (called from World.step after abilities) ---
