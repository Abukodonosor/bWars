## Neutral creeps and mercenary camps (docs/NEUTRALS.md).
##
## Creep AI per camp member: IDLE at its home spot (asleep during its
## sleeps_at phase), FIGHT once the camp is aggroed, RETURN when it strays past
## the camp's leash radius or runs out of targets. Returning creeps ignore
## attacks, regenerate quickly and are fully healed at home. Aggro is per camp
## (group aggro, WC3 pulling): a player unit inside the guard radius, or any
## hit on a camp member, wakes and alerts every member, plus camps whose centres
## are within CALL_RADIUS.
##
## Deaths pay the creep's bounty to the killer's owner and roll its drop table
## on the seeded RNG; drops become pickups (their own id sequence, like
## projectiles) that the nearest hero walks over to collect. Hero XP for creep
## kills stays in heroes.gd (the unit's level and xp fields).
##
## Neutral structures are buildings with a "destructible" block: obstacles
## (logs, boulders, webs) that block paths until destroyed and may regrow,
## caches that pay a big bounty, and spawners (nests, mounds, egg sacs) that
## feed their camp with waves until destroyed. Player units fight obstacles
## and caches only on an explicit order. Creeps may fire a death ability
## (puffball spore clouds); rooted creeps (speed 0, plants) only fight what
## they can reach.
##
## Mercenary camps are neutral buildings with a "mercenary" block: a player
## with a unit nearby hires from a limited, restocking stock (TRAIN command on
## the camp).
##
## Deterministic: camps, creeps, pickups and stock are integer state iterated
## in id order and covered by hash_into().
extends RefCounted

const Fixed = preload("fixed.gd")
const GameData = preload("game_data.gd")
const Entity = preload("entity.gd")
const Raids = preload("raids.gd")

enum State { IDLE, FIGHT, RETURN }

const NEUTRAL := -1
## Idle camps look for intruders this often (staggered by camp id).
const SCAN_TICKS := 5
## Nocturnal creeps see this much further at night (percent of guard radius).
const NIGHT_AGGRO_PCT := 150
## Hunting roamers ignore units with a friend this close (they want stragglers)...
const LONE_RADIUS := 6 * Fixed.SCALE
## ...unless it is a worker this far from its owner's buildings.
const WORKER_SAFE_RADIUS := 12 * Fixed.SCALE
## Camps whose centres are this close answer each other's call (world units).
const CALL_RADIUS := 8 * Fixed.SCALE
## Returning creeps regenerate this percent of max HP per second.
const RETURN_REGEN_PCT := 10
## A creep this close to its home spot counts as home.
const HOME_EPSILON := Fixed.SCALE / 4
## A respawn blocked by player units nearby retries after this many ticks.
const RESPAWN_RETRY_TICKS := Fixed.TICK_RATE
## Pickups are collected by a hero whose body is this close (edge to point).
const PICKUP_RANGE := Fixed.SCALE
## Inventory slots every hero has before item_slot unlocks add more.
const BASE_ITEM_SLOTS := 2
## Defaults by camp difficulty: leash radius in world units.
const LEASH_BY_DIFFICULTY := {"easy": 14.0, "medium": 16.0, "hard": 18.0, "boss": 20.0}
const DEFAULT_LEASH := 16.0


class Camp:
	## Map object id.
	var id: int
	var name: String = ""
	var difficulty: String = "easy"
	var hero_level: int = 1
	var center := Vector2i.ZERO
	## Aggro (guard) and leash radii, fixed-point.
	var aggro: int = 0
	var leash: int = 0
	## 0 = never respawns.
	var respawn_ticks: int = 0
	var respawn_left: int = 0
	## What to bring back on respawn: [{unit, pos}] in map order.
	var spawns: Array[Dictionary] = []
	## Live member entity ids, ascending.
	var members: Array[int] = []
	## Enemy the camp is fighting (-1 = calm).
	var target: int = -1
	## Camp ids that answer this camp's call, ascending.
	var linked: Array[int] = []
	## Live neutral structure entity ids in this camp, ascending.
	var structures: Array[int] = []
	## Roaming camps: the loop walked (spawn centre first), the waypoint walked
	## to, and whether they hunt only stragglers and workers.
	var patrol: Array[Vector2i] = []
	var patrol_index: int = 0
	var hunt := false
	var origin := Vector2i.ZERO

	func hash_into(h) -> void:
		h.add_int(id)
		h.add_int(respawn_left)
		h.add_int(target)
		h.add_int(members.size())
		for m in members:
			h.add_int(m)
		h.add_int(structures.size())
		for s in structures:
			h.add_int(s)
		h.add_vec(center)
		h.add_int(patrol_index)


class Creep:
	var camp_id: int
	var home := Vector2i.ZERO
	## Home relative to the camp centre (roaming camps move their centre).
	var offset := Vector2i.ZERO
	var state: int = State.IDLE
	var target: int = -1
	## Milli-HP banked by return regeneration.
	var regen_acc: int = 0

	func hash_into(h) -> void:
		h.add_int(camp_id)
		h.add_vec(home)
		h.add_int(state)
		h.add_int(target)
		h.add_int(regen_acc)


## A live destructible structure.
class Structure:
	var camp_id: int = -1
	## Spawner: ticks to the next wave, and the live units it spawned.
	var timer: int = 0
	var spawned: Array[int] = []

	func hash_into(h) -> void:
		h.add_int(camp_id)
		h.add_int(timer)
		h.add_int(spawned.size())
		for s in spawned:
			h.add_int(s)


class Pickup:
	var id: int
	var item: String
	var position := Vector2i.ZERO
	## Creep type that dropped it (for the client's tooltip).
	var source_type: String = ""

	func hash_into(h) -> void:
		h.add_int(id)
		h.add_str(item)
		h.add_vec(position)


## The World (untyped: world.gd preloads this file). Weak, like combat.gd.
var world:
	get:
		return _world_ref.get_ref()
var _world_ref: WeakRef
## Camp id -> Camp, and the ids ascending for ordered iteration.
var _camps: Dictionary = {}
var _camp_ids: Array[int] = []
## Creep entity id -> Creep.
var _creeps: Dictionary = {}
var _pickups: Array[Pickup] = []
var _next_pickup_id := 1
## Mercenary building entity id -> [{stock, timer}] parallel to its offers.
var _merc: Dictionary = {}
var _merc_ids: Array[int] = []
## Destructible building entity id -> Structure.
var _structs: Dictionary = {}
## Destroyed structures waiting to regrow: [{type, pos, left}] in death order.
var _regrow: Array[Dictionary] = []
## Tests and tools: -1 = follow the world clock, 0 = force day, 1 = force night.
var night_override: int = -1
## Raid clocks and waves (sim/raids.gd). Off until the match sets a pressure.
var raids: Raids
## Map centre and size (fixed-point), set by map_setup; raids use them.
var has_map := false
var map_center := Vector2i.ZERO
var map_size := Vector2i.ZERO
var _night := false
var _night_tick := -1
var _has_clock := -1


func _init(owner_world) -> void:
	_world_ref = weakref(owner_world)
	raids = Raids.new(self)


func set_map_size(size: Vector2) -> void:
	has_map = true
	map_size = Vector2i(Fixed.from_float(size.x), Fixed.from_float(size.y))
	map_center = map_size / 2


## Spawns a neutral unit that is not a camp member (raiders, hazards). Units
## with a creep life (hazards, sky hunters) leave or expire after it.
func spawn_neutral(type_id: String, pos: Vector2i) -> Entity:
	var e: Entity = world.spawn_unit(type_id, NEUTRAL, pos)
	var life: int = (world.data.units[type_id] as GameData.UnitDef).creep_life_ticks
	if life > 0:
		world.abilities._state(e).life_left = life
	return e


# --- Setup ---

## Registers a camp from a map creep_camps entry (load time: floats allowed).
func add_camp(c: Dictionary) -> void:
	var camp := Camp.new()
	camp.id = int(c["id"])
	camp.name = str(c.get("name", "Creep camp"))
	camp.difficulty = str(c.get("difficulty", _difficulty_from_level(int(c.get("level", 1)))))
	camp.hero_level = int(c.get("hero_level", 1))
	camp.center = Vector2i(Fixed.from_float(float(c["x"])), Fixed.from_float(float(c["y"])))
	var guard := float(c.get("guard_radius", 6.0))
	camp.aggro = Fixed.from_float(guard)
	camp.leash = Fixed.from_float(maxf(guard, float(c.get("leash_radius", LEASH_BY_DIFFICULTY.get(camp.difficulty, DEFAULT_LEASH)))))
	var respawn := float(c.get("respawn", 0.0))
	camp.respawn_ticks = Fixed.seconds_to_ticks(respawn) if respawn > 0.0 else 0
	camp.origin = camp.center
	camp.hunt = bool(c.get("hunt", false))
	var route: Variant = c.get("patrol", [])
	if route is Array and not (route as Array).is_empty():
		camp.patrol.append(camp.center)
		for wp: Variant in route:
			if wp is Dictionary:
				camp.patrol.append(Vector2i(Fixed.from_float(float(wp.get("x", 0.0))), Fixed.from_float(float(wp.get("y", 0.0)))))
		camp.patrol_index = 1
	_camps[camp.id] = camp
	_camp_ids.append(camp.id)
	_camp_ids.sort()
	_relink()


## Makes an existing neutral unit a member of a camp (map setup and respawn).
func add_creep(e: Entity, camp_id: int, record_spawn: bool = true) -> void:
	var camp: Camp = _camps.get(camp_id)
	if camp == null or e == null:
		return
	var c := Creep.new()
	c.camp_id = camp_id
	c.home = e.position
	c.offset = e.position - camp.center
	_creeps[e.id] = c
	camp.members.append(e.id)
	if record_spawn:
		camp.spawns.append({"unit": e.type_id, "pos": e.position})


## Called for every new building: mercenary camps start fully stocked.
func on_building_spawned(b: Entity) -> void:
	var bd: GameData.BuildingDef = world.data.buildings[b.type_id]
	if bd.destructible:
		var s := Structure.new()
		s.timer = int(bd.spawner.get("interval_ticks", 0))
		_structs[b.id] = s
	if not bd.is_mercenary():
		return
	var slots: Array[Dictionary] = []
	for o: Dictionary in bd.merc_offers:
		slots.append({"stock": int(o["stock"]), "timer": 0})
	_merc[b.id] = slots
	_merc_ids.append(b.id)


## Makes a neutral structure part of a camp (map setup and camp respawn).
func add_structure(b: Entity, camp_id: int, record_spawn: bool = true) -> void:
	var camp: Camp = _camps.get(camp_id)
	var s: Structure = _structs.get(b.id) if b != null else null
	if camp == null or s == null:
		return
	s.camp_id = camp_id
	camp.structures.append(b.id)
	if record_spawn:
		camp.spawns.append({"building": b.type_id, "pos": b.position})


func _relink() -> void:
	for id in _camp_ids:
		var a: Camp = _camps[id]
		a.linked.clear()
		for other_id in _camp_ids:
			if other_id != id and Fixed.dist(a.center, (_camps[other_id] as Camp).center) <= CALL_RADIUS:
				a.linked.append(other_id)


static func _difficulty_from_level(level: int) -> String:
	return ["easy", "medium", "hard"][clampi(level - 1, 0, 2)]


# --- Queries (client, editor, tests) ---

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


func is_structure(e: Entity) -> bool:
	return e != null and _structs.has(e.id)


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


## Whether this creep is sleeping right now (idle in its sleeps_at phase).
func is_asleep(e: Entity) -> bool:
	var c: Creep = _creeps.get(e.id) if e != null else null
	if c == null or c.state != State.IDLE:
		return false
	var phase := (world.data.units[e.type_id] as GameData.UnitDef).sleeps_at
	return not phase.is_empty() and (phase == "night") == is_night()


func is_night() -> bool:
	if night_override >= 0:
		return night_override == 1
	# Asked for every creep a unit considers attacking: cache per tick.
	if _night_tick != world.tick:
		_night_tick = world.tick
		# The world clock (day/night) is optional; without it it is always day.
		if _has_clock < 0:
			_has_clock = 1 if world.has_method("is_night") else 0
		_night = _has_clock == 1 and world.is_night()
	return _night


## Item pickups on the ground, in id order. Treat as read-only.
func pickups() -> Array[Pickup]:
	return _pickups


## Hero inventory (item ids), via the hero record so it survives death.
func hero_items(e: Entity) -> Array[String]:
	var r = world.heroes.record_of(e)
	return r.items if r != null else ([] as Array[String])


func item_capacity(r) -> int:
	return BASE_ITEM_SLOTS + world.heroes.item_slots(r)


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

func tick() -> void:
	var first_new: int = world.events.size()
	_scan_events()
	_roam()
	_scan_camps()
	_spawn_waves()
	_respawns()
	_regrow_structures()
	_collect_pickups()
	_restock()
	raids.tick()
	_late_deaths(first_new)


## Deaths caused during this pass (death bursts, kamikazes) come after the
## ability pass already handled XP and hero deaths: finish them here.
func _late_deaths(from: int) -> void:
	var i := from
	while i < world.events.size():
		var ev: Dictionary = world.events[i]
		i += 1
		if ev["type"] != "died":
			continue
		var victim: Entity = world._by_id.get(ev["id"])
		var killer: Entity = world._by_id.get(ev["killer"])
		if victim != null:
			world.heroes.on_death(victim, killer.owner if killer != null else -1)
		if _creeps.has(ev["id"]):
			_on_creep_died(ev)
		elif _structs.has(ev["id"]):
			_on_structure_died(ev)
		elif int(ev["owner"]) == NEUTRAL and int(ev["kind"]) == Entity.Kind.UNIT:
			_on_neutral_unit_died(ev)


## This tick's deaths (bounty, drops, cleared camps) and hits on creeps (aggro).
func _scan_events() -> void:
	for ev: Dictionary in world.events.duplicate():
		match ev["type"]:
			"died":
				if _creeps.has(ev["id"]):
					_on_creep_died(ev)
				elif _structs.has(ev["id"]):
					_on_structure_died(ev)
				elif int(ev["owner"]) == NEUTRAL and int(ev["kind"]) == Entity.Kind.UNIT:
					_on_neutral_unit_died(ev)
			"damaged", "ability_damage":
				var camp_id := -1
				var c: Creep = _creeps.get(ev["id"])
				if c != null and c.state != State.RETURN:
					camp_id = c.camp_id
				elif c == null and _structs.has(ev["id"]):
					camp_id = (_structs[ev["id"]] as Structure).camp_id
				if camp_id < 0:
					continue
				var attacker: Entity = world.get_entity(ev.get("attacker", ev.get("source", -1)))
				if attacker != null and attacker.owner >= 0:
					_alert(_camps[camp_id], attacker, true)


func _on_creep_died(ev: Dictionary) -> void:
	var id: int = ev["id"]
	var c: Creep = _creeps[id]
	_creeps.erase(id)
	var camp: Camp = _camps[c.camp_id]
	camp.members.erase(id)
	var ud: GameData.UnitDef = world.data.units[ev["type_id"]]
	var killer: Entity = world._by_id.get(ev["killer"])
	var player: int = killer.owner if killer != null else NEUTRAL
	for sid in _structs:
		(_structs[sid] as Structure).spawned.erase(id)
	if not ud.death_ability.is_empty():
		_death_burst(world._by_id.get(id), ud.death_ability)
	if player >= 0 and not ud.creep_bounty.is_empty():
		world.add_resources(player, ud.creep_bounty)
		world._event("bounty", {"player": player, "victim": id, "type_id": ud.id, "amounts": ud.creep_bounty,
			"pos": ev["pos"]})
	var n := 0
	for d: Dictionary in ud.creep_drops:
		if world.rng.range_int(1, 100) <= int(d["chance"]):
			_drop(str(d["item"]), ev["pos"] + Vector2i((n % 3 - 1) * Fixed.SCALE / 2, (n / 3) * Fixed.SCALE / 2), ud.id)
			n += 1
	_check_cleared(camp, player)


## Raiders, summons and hazards: bounty to the killer's owner (defending pays),
## death abilities go off. Hero XP for them comes from heroes.gd as for creeps.
func _on_neutral_unit_died(ev: Dictionary) -> void:
	var id: int = ev["id"]
	var ud: GameData.UnitDef = world.data.units[ev["type_id"]]
	for sid in _structs:
		(_structs[sid] as Structure).spawned.erase(id)
	if not ud.death_ability.is_empty():
		_death_burst(world._by_id.get(id), ud.death_ability)
	var killer: Entity = world._by_id.get(ev["killer"])
	var player: int = killer.owner if killer != null else NEUTRAL
	if player >= 0 and not ud.creep_bounty.is_empty():
		world.add_resources(player, ud.creep_bounty)
		world._event("bounty", {"player": player, "victim": id, "type_id": ud.id, "amounts": ud.creep_bounty, "pos": ev["pos"]})


## Roaming camps walk their patrol loop while calm, carrying their creeps'
## home spots along (so leash and return work wherever they are).
func _roam() -> void:
	for id in _camp_ids:
		var camp: Camp = _camps[id]
		if camp.patrol.is_empty() or camp.members.is_empty() or camp.target >= 0 or not _all_home(camp):
			continue
		var speed := 0
		for m in camp.members:
			var u: Entity = world.get_entity(m)
			if u != null and (speed == 0 or u.speed < speed):
				speed = u.speed
		# Wait for stragglers so the pack stays together.
		var lagging := false
		for m in camp.members:
			var u: Entity = world.get_entity(m)
			if u != null and Fixed.dist(u.position, (_creeps[m] as Creep).home) > Fixed.SCALE:
				lagging = true
		if lagging or speed <= 0:
			continue
		var goal: Vector2i = camp.patrol[camp.patrol_index]
		camp.center = Fixed.step_toward(camp.center, goal, speed)
		if camp.center == goal:
			camp.patrol_index = (camp.patrol_index + 1) % camp.patrol.size()
		for m in camp.members:
			var c: Creep = _creeps[m]
			c.home = camp.center + c.offset


func _check_cleared(camp: Camp, player: int) -> void:
	if camp.members.is_empty() and camp.structures.is_empty():
		camp.target = -1
		camp.respawn_left = camp.respawn_ticks
		world._event("camp_cleared", {"camp": camp.id, "player": player, "respawn_ticks": camp.respawn_ticks})


## A dying creep's death ability goes off where it fell (the body is still
## indexed this tick, so it can be the effects' source).
func _death_burst(victim: Entity, ability_id: String) -> void:
	var a: GameData.AbilityDef = world.data.abilities.get(ability_id)
	if victim == null or a == null:
		return
	world._event("death_burst", {"id": victim.id, "ability": ability_id, "pos": victim.position, "radius": a.radius})
	world.abilities._apply_effects(victim, a, 1, null, victim.position, false)


func _on_structure_died(ev: Dictionary) -> void:
	var id: int = ev["id"]
	var s: Structure = _structs[id]
	_structs.erase(id)
	var bd: GameData.BuildingDef = world.data.buildings[ev["type_id"]]
	var killer: Entity = world._by_id.get(ev["killer"])
	var player: int = killer.owner if killer != null else NEUTRAL
	world._event("structure_destroyed", {"id": id, "type_id": bd.id, "player": player, "pos": ev["pos"],
		"opens_path": bd.blocks_pathing})
	if player >= 0:
		if not bd.dest_bounty.is_empty():
			world.add_resources(player, bd.dest_bounty)
			world._event("bounty", {"player": player, "victim": id, "type_id": bd.id, "amounts": bd.dest_bounty,
				"pos": ev["pos"]})
		if bd.dest_xp > 0:
			_share_xp(player, ev["pos"], bd.dest_xp)
	var n := 0
	for d: Dictionary in bd.dest_drops:
		if world.rng.range_int(1, 100) <= int(d["chance"]):
			_drop(str(d["item"]), ev["pos"] + Vector2i((n % 3 - 1) * Fixed.SCALE / 2, (n / 3) * Fixed.SCALE / 2), bd.id)
			n += 1
	if s.camp_id >= 0:
		var camp: Camp = _camps[s.camp_id]
		camp.structures.erase(id)
		_check_cleared(camp, player)
	elif bd.dest_respawn_ticks > 0:
		_regrow.append({"type": bd.id, "pos": ev["pos"], "left": bd.dest_respawn_ticks})


## Structure XP: split evenly between the player's heroes in XP range.
func _share_xp(player: int, pos: Vector2i, amount: int) -> void:
	var takers: Array[Entity] = []
	for r in world.heroes.records:
		var h: Entity = world.get_entity(r.entity_id)
		if h != null and h.owner == player and not h.hidden \
				and Fixed.dist(h.position, pos) <= (world.data.heroes[h.type_id] as GameData.HeroDef).xp_radius:
			takers.append(h)
	takers.sort_custom(func(a: Entity, b: Entity) -> bool: return a.id < b.id)
	for h in takers:
		world.heroes.add_xp(h, amount / takers.size())


## Spawners send a wave every interval while below their cap. A calm camp's
## spawner only keeps one wave standing guard; waves up to max_alive come
## while the camp fights (keeps idle maps light: every unit costs per tick).
func _spawn_waves() -> void:
	var ids: Array = _structs.keys()
	ids.sort()
	for id: int in ids:
		var b: Entity = world.get_entity(id)
		var s: Structure = _structs[id]
		if b == null:
			continue
		var sp: Dictionary = (world.data.buildings[b.type_id] as GameData.BuildingDef).spawner
		if sp.is_empty():
			continue
		var cap := int(sp["max_alive"])
		if s.camp_id >= 0 and (_camps[s.camp_id] as Camp).target < 0:
			cap = mini(cap, int(sp["count"]))
		if s.spawned.size() >= cap:
			continue
		s.timer -= 1
		if s.timer > 0:
			continue
		s.timer = int(sp["interval_ticks"])
		var n := mini(int(sp["count"]), cap - s.spawned.size())
		var wave: Array[int] = []
		for k in n:
			var at := b.position + _ring(k + s.spawned.size(), b.radius + Fixed.SCALE)
			var e: Entity = world.spawn_unit(sp["unit"], NEUTRAL, at)
			s.spawned.append(e.id)
			wave.append(e.id)
			if s.camp_id >= 0:
				add_creep(e, s.camp_id, false)
				var camp: Camp = _camps[s.camp_id]
				if camp.target >= 0:
					var c: Creep = _creeps[e.id]
					c.state = State.FIGHT
					c.target = camp.target
		world._event("structure_spawned", {"id": id, "units": wave})


## Eight fixed directions around a point (integer, deterministic).
static func _ring(k: int, r: int) -> Vector2i:
	const DIRS := [Vector2i(1000, 0), Vector2i(0, 1000), Vector2i(-1000, 0), Vector2i(0, -1000),
		Vector2i(707, 707), Vector2i(-707, 707), Vector2i(-707, -707), Vector2i(707, -707)]
	var d: Vector2i = DIRS[k % 8]
	return Vector2i(d.x * r / 1000, d.y * r / 1000)


## Obstacles outside camps regrow after their respawn time, unless a unit is
## standing on the spot.
func _regrow_structures() -> void:
	var left: Array[Dictionary] = []
	for g: Dictionary in _regrow:
		g["left"] = int(g["left"]) - 1
		if int(g["left"]) > 0:
			left.append(g)
			continue
		var r: int = (world.data.buildings[g["type"]] as GameData.BuildingDef).radius
		var blocked := false
		for e: Entity in world.entities():
			if e.alive and e.is_unit() and Fixed.dist(e.position, g["pos"]) <= r + e.radius:
				blocked = true
				break
		if blocked:
			g["left"] = RESPAWN_RETRY_TICKS
			left.append(g)
			continue
		var b: Entity = world.spawn_building(g["type"], NEUTRAL, g["pos"])
		world._event("structure_regrown", {"id": b.id, "type_id": b.type_id, "pos": b.position})
	_regrow = left


func _drop(item: String, pos: Vector2i, source_type: String) -> void:
	var p := Pickup.new()
	p.id = _next_pickup_id
	_next_pickup_id += 1
	p.item = item
	p.position = pos
	p.source_type = source_type
	_pickups.append(p)
	world._event("item_dropped", {"pickup": p.id, "item": item, "pos": pos, "source": source_type})


## Alerts a camp (and the camps it calls) to `enemy`. Sleepers wake up.
func _alert(camp: Camp, enemy: Entity, call: bool) -> void:
	var was_calm := camp.target < 0
	camp.target = enemy.id
	for m in camp.members:
		var c: Creep = _creeps[m]
		if c.state == State.IDLE:
			c.state = State.FIGHT
			c.target = enemy.id
	if was_calm:
		world._event("camp_aggro", {"camp": camp.id, "target": enemy.id, "player": enemy.owner})
	if call:
		for other_id in camp.linked:
			var other: Camp = _camps[other_id]
			if other.target < 0 and not other.members.is_empty():
				_alert(other, enemy, false)


## Calm, awake camps look for intruders inside their guard radius. A camp
## whose members have all gone home calms down.
func _scan_camps() -> void:
	var tick: int = world.tick
	for id in _camp_ids:
		var camp: Camp = _camps[id]
		if camp.members.is_empty():
			continue
		if camp.target >= 0:
			if _all_home(camp):
				camp.target = -1
			continue
		if (tick + id) % SCAN_TICKS != 0 or _all_asleep(camp):
			continue
		var enemy := _intruder(camp)
		if enemy != null:
			_alert(camp, enemy, true)


func _all_home(camp: Camp) -> bool:
	for m in camp.members:
		if (_creeps[m] as Creep).state != State.IDLE:
			return false
	return true


func _all_asleep(camp: Camp) -> bool:
	for m in camp.members:
		if not is_asleep(world.get_entity(m)):
			return false
	return true


## Nearest visible player unit inside the guard radius that some member can
## attack; ties go to the lower id.
func _intruder(camp: Camp) -> Entity:
	var best: Entity = null
	var best_d := 0
	var reach := camp.aggro
	if is_night():
		for m in camp.members:
			var u: Entity = world.get_entity(m)
			if u != null and (world.data.units[u.type_id] as GameData.UnitDef).sleeps_at == "day":
				reach = camp.aggro * NIGHT_AGGRO_PCT / 100
				break
	for e: Entity in world.entities():
		if not e.alive or e.kind != Entity.Kind.UNIT or e.owner < 0 or e.hidden or e.burrowed:
			continue
		var d := Fixed.dist(e.position, camp.center) - e.radius
		if d > reach or (best != null and d >= best_d):
			continue
		if camp.hunt and not _prey(e):
			continue
		for m in camp.members:
			if world.can_attack(world.get_entity(m), e):
				best = e
				best_d = d
				break
	return best


## Hunters want stragglers: a unit with no friend within LONE_RADIUS, or a
## worker away from its owner's buildings.
func _prey(e: Entity) -> bool:
	if (world.data.units[e.type_id] as GameData.UnitDef).has_tag(GameData.TAG_WORKER):
		var safe := false
		for b: Entity in world.entities():
			if b.alive and b.kind == Entity.Kind.BUILDING and b.owner == e.owner \
					and Fixed.dist(b.position, e.position) <= WORKER_SAFE_RADIUS + b.radius:
				safe = true
				break
		if not safe:
			return true
	for f: Entity in world.entities():
		if f != e and f.alive and f.kind == Entity.Kind.UNIT and f.owner == e.owner and Fixed.dist(f.position, e.position) <= LONE_RADIUS:
			return false
	return true


func _respawns() -> void:
	for id in _camp_ids:
		var camp: Camp = _camps[id]
		if camp.respawn_ticks <= 0 or not camp.members.is_empty() or not camp.structures.is_empty() or camp.respawn_left <= 0:
			continue
		camp.respawn_left -= 1
		if camp.respawn_left > 0:
			continue
		if _player_near(camp):
			camp.respawn_left = RESPAWN_RETRY_TICKS
			continue
		camp.center = camp.origin
		camp.patrol_index = 1 if not camp.patrol.is_empty() else 0
		for s: Dictionary in camp.spawns:
			if s.has("building"):
				add_structure(world.spawn_building(s["building"], NEUTRAL, s["pos"]), camp.id, false)
			else:
				add_creep(world.spawn_unit(s["unit"], NEUTRAL, s["pos"]), camp.id, false)
		world._event("camp_respawned", {"camp": camp.id, "units": camp.members.duplicate()})


func _player_near(camp: Camp) -> bool:
	for e: Entity in world.entities():
		if e.alive and e.kind == Entity.Kind.UNIT and e.owner >= 0 \
				and Fixed.dist(e.position, camp.center) <= camp.aggro + e.radius:
			return true
	return false


## Heroes walking over a pickup take it if they have a free slot; the lowest
## hero entity id wins a tie.
func _collect_pickups() -> void:
	if _pickups.is_empty():
		return
	var heroes: Array[Entity] = []
	for r in world.heroes.records:
		var h: Entity = world.get_entity(r.entity_id)
		if h != null and not h.hidden and r.items.size() < item_capacity(r):
			heroes.append(h)
	if heroes.is_empty():
		return
	heroes.sort_custom(func(a: Entity, b: Entity) -> bool: return a.id < b.id)
	var left: Array[Pickup] = []
	for p in _pickups:
		var taker: Entity = null
		for h in heroes:
			var r = world.heroes.record_of(h)
			if r.items.size() < item_capacity(r) and Fixed.dist(h.position, p.position) <= h.radius + PICKUP_RANGE:
				taker = h
				break
		if taker == null:
			left.append(p)
			continue
		var rec = world.heroes.record_of(taker)
		rec.items.append(p.item)
		world._event("item_picked", {"pickup": p.id, "item": p.item, "hero": taker.id, "player": taker.owner})
	_pickups = left


func _restock() -> void:
	for bid in _merc_ids:
		var b: Entity = world.get_entity(bid)
		if b == null:
			continue
		var offers: Array[Dictionary] = (world.data.buildings[b.type_id] as GameData.BuildingDef).merc_offers
		var slots: Array = _merc[bid]
		for i in offers.size():
			var s: Dictionary = slots[i]
			if int(s["stock"]) >= int(offers[i]["stock"]) or int(s["timer"]) <= 0:
				continue
			s["timer"] = int(s["timer"]) - 1
			if int(s["timer"]) == 0:
				s["stock"] = int(s["stock"]) + 1
				if int(s["stock"]) < int(offers[i]["stock"]):
					s["timer"] = int(offers[i]["restock_ticks"])
				world._event("merc_restocked", {"building": bid, "unit": offers[i]["unit"], "stock": s["stock"]})


func hash_into(h) -> void:
	h.add_int(_camp_ids.size())
	for id in _camp_ids:
		(_camps[id] as Camp).hash_into(h)
	var ids: Array = _creeps.keys()
	ids.sort()
	h.add_int(ids.size())
	for id: int in ids:
		h.add_int(id)
		(_creeps[id] as Creep).hash_into(h)
	h.add_int(_next_pickup_id)
	h.add_int(_pickups.size())
	for p in _pickups:
		p.hash_into(h)
	var sids: Array = _structs.keys()
	sids.sort()
	h.add_int(sids.size())
	for id: int in sids:
		h.add_int(id)
		(_structs[id] as Structure).hash_into(h)
	raids.hash_into(h)
	h.add_int(_regrow.size())
	for g: Dictionary in _regrow:
		h.add_str(g["type"])
		h.add_vec(g["pos"])
		h.add_int(g["left"])
	for bid in _merc_ids:
		h.add_int(bid)
		for s: Dictionary in _merc[bid]:
			h.add_int(s["stock"])
			h.add_int(s["timer"])
