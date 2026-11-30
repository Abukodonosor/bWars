## Neutral camps, first layer (sim/neutral.gd extends the chain): constants,
## the Camp / Creep / Structure records, state, and registering camps,
## creeps, structures and mercenary camps.
extends RefCounted

const Fixed = preload("../fixed.gd")
const GameData = preload("../game_data.gd")
const Entity = preload("../entity.gd")
const Raids = preload("../raids.gd")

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
