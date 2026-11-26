## What the bot is allowed to know: vision and memory, as a player has.
##
## Fog of war: when the match runs it (`world.vision`, sim/vision.gd,
## enabled) the bot asks the sim (`is_visible`, `can_see` for stealth and
## burrow), so it sees exactly what a human would. With the shroud off it
## still plays fair on its own: an enemy is visible only within sight of one of its
## units or buildings (the same radius the sim uses for target acquisition,
## or `world.vision_range(e)` once day/night exists). Only a difficulty with
## reveal_map (Brutal) sees everything.
##
## Memory keeps what was seen: enemy buildings until their spot is seen empty,
## enemy units for MEMORY_SECONDS (an estimate of the enemy army), and
## neutral creeps (camps to clear or avoid).
extends RefCounted

const Fixed = preload("../fixed.gd")
const GameData = preload("../game_data.gd")
const Entity = preload("../entity.gd")
const Metrics = preload("metrics.gd")

## Vision grid cell (fixed-point): 2 world units.
const CELL := 2 * Fixed.SCALE
## Sight of a finished building (world units), when the sim gives none.
const BUILDING_SIGHT := 9 * Fixed.SCALE
const MEMORY_SECONDS := 45
## Map size used when the world has no real bounds (tests): room around the
## entities present at start.
const PAD := 40 * Fixed.SCALE

var _world_ref: WeakRef
var world:
	get:
		return _world_ref.get_ref()
var player := 0
var reveal := false
var _origin := Vector2i.ZERO
var _w := 1
var _h := 1
var _grid := PackedByteArray()
var _grid_tick := -1

## Enemy player buildings: id -> {"type", "pos", "owner", "seen"}.
var buildings: Dictionary = {}
## Enemy player units: id -> {"type", "pos", "owner", "seen", "power"}.
var units: Dictionary = {}
## Neutral creeps: id -> {"type", "pos", "seen", "power"}.
var creeps: Dictionary = {}
## Last tick any enemy player building was first seen (scouting freshness).
var last_new_building_tick := -1


func _init(w, p: int, reveal_map: bool) -> void:
	_world_ref = weakref(w)
	player = p
	reveal = reveal_map
	var b: Rect2i = w.map_bounds
	if b.size.x > 0 and b.size.x < 100_000_000:
		_origin = b.position
		_w = maxi(1, b.size.x / CELL + 1)
		_h = maxi(1, b.size.y / CELL + 1)
	else:
		var lo := Vector2i(1 << 40, 1 << 40)
		var hi := -lo
		for e: Entity in w.entities():
			lo = Vector2i(mini(lo.x, e.position.x), mini(lo.y, e.position.y))
			hi = Vector2i(maxi(hi.x, e.position.x), maxi(hi.y, e.position.y))
		if lo.x > hi.x:
			lo = Vector2i.ZERO
			hi = Vector2i.ZERO
		_origin = lo - Vector2i(PAD, PAD)
		_w = (hi.x - lo.x + 2 * PAD) / CELL + 1
		_h = (hi.y - lo.y + 2 * PAD) / CELL + 1
	_grid.resize(_w * _h)


## The sim's fog of war when it is on (then it is the authority), else null.
func _sim_fog():
	var f = world.get("vision")
	if f == null or not f.has_method("is_visible") or not bool(f.get("enabled")):
		return null
	# A match-wide reveal (the human's vs-bot reveal toggle) shows the sim
	# everything; the bot keeps to its own sight then, unless its difficulty
	# reveals (handled by `reveal`).
	if bool(f.get("reveal_map")):
		return null
	return f


## Rebuilds the vision grid from own units and buildings.
func refresh_vision(own: Array) -> void:
	if reveal or _sim_fog() != null:
		return
	_grid.fill(0)
	var w = world
	var has_vr: bool = w.has_method("vision_range")
	for e: Entity in own:
		if e.hidden:
			continue
		var r := 0
		if has_vr:
			r = int(w.vision_range(e))
		elif e.kind == Entity.Kind.BUILDING:
			r = BUILDING_SIGHT
		else:
			var ud: GameData.UnitDef = w.data.units.get(e.type_id)
			r = ud.acquire_range if ud != null else BUILDING_SIGHT
		_stamp(e.position, r)
	_grid_tick = w.tick


func _stamp(p: Vector2i, r: int) -> void:
	var cx := (p.x - _origin.x) / CELL
	var cy := (p.y - _origin.y) / CELL
	var rc := r / CELL
	var r2 := rc * rc + rc
	for dy in range(-rc, rc + 1):
		var y := cy + dy
		if y < 0 or y >= _h:
			continue
		for dx in range(-rc, rc + 1):
			if dx * dx + dy * dy > r2:
				continue
			var x := cx + dx
			if x >= 0 and x < _w:
				_grid[y * _w + x] = 1


func sees(pos: Vector2i) -> bool:
	if reveal:
		return true
	var f = _sim_fog()
	if f != null:
		return f.is_visible(player, pos)
	var x := (pos.x - _origin.x) / CELL
	var y := (pos.y - _origin.y) / CELL
	if x < 0 or y < 0 or x >= _w or y >= _h:
		return false
	return _grid[y * _w + x] == 1


func sees_entity(e: Entity) -> bool:
	if e.hidden:
		return false
	if reveal:
		return true
	var f = _sim_fog()
	if f != null and f.has_method("can_see"):
		return f.can_see(player, e)
	return sees(e.position)


## Records what is visible now; forgets what is seen to be gone.
func remember(visible_enemy_units: Array, visible_enemy_buildings: Array, visible_creeps: Array) -> void:
	var w = world
	var now: int = w.tick
	for e: Entity in visible_enemy_buildings:
		if not buildings.has(e.id):
			last_new_building_tick = now
		buildings[e.id] = {"type": e.type_id, "pos": e.position, "owner": e.owner, "seen": now}
	for e: Entity in visible_enemy_units:
		units[e.id] = {"type": e.type_id, "pos": e.position, "owner": e.owner, "seen": now,
			"power": Metrics.entity_power(w, e), "worker": _is_worker(e)}
	for e: Entity in visible_creeps:
		creeps[e.id] = {"type": e.type_id, "pos": e.position, "seen": now, "power": Metrics.entity_power(w, e)}
	# A remembered building whose spot is in sight but that is not there any
	# more is gone (destroyed or cancelled).
	for id: int in buildings.keys():
		var rec: Dictionary = buildings[id]
		if rec["seen"] != now and sees(rec["pos"]) and w.get_entity(id) == null:
			buildings.erase(id)
	var horizon: int = now - MEMORY_SECONDS * Fixed.TICK_RATE
	for id: int in units.keys():
		if units[id]["seen"] < horizon:
			units.erase(id)
	for id: int in creeps.keys():
		var rec: Dictionary = creeps[id]
		if rec["seen"] != now and sees(rec["pos"]) and (w.get_entity(id) == null or w.get_entity(id).hidden):
			creeps.erase(id)


## A death the bot could see (killed in its vision) is forgotten at once.
func on_died(id: int, pos: Vector2i) -> void:
	if sees(pos):
		units.erase(id)
		creeps.erase(id)
		buildings.erase(id)


func _is_worker(e: Entity) -> bool:
	var ud: GameData.UnitDef = world.data.units.get(e.type_id)
	return ud != null and ud.has_tag(GameData.TAG_WORKER)


## Estimated power of the enemy army (non-workers seen recently).
func enemy_army_power() -> int:
	var total := 0
	for id: int in units:
		var rec: Dictionary = units[id]
		if not rec["worker"]:
			total += int(rec["power"])
	return total


## Remembered enemy buildings, nearest to `from` first.
func known_buildings_by_distance(from: Vector2i) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: int in buildings:
		var rec: Dictionary = buildings[id].duplicate()
		rec["id"] = id
		rec["d"] = Fixed.dist(from, rec["pos"])
		out.append(rec)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["d"] < b["d"] or (a["d"] == b["d"] and a["id"] < b["id"]))
	return out


## Creep camps from memory: clusters of creeps within 8 units, as
## [{"pos", "power", "count"}] in a stable order.
func creep_camps() -> Array[Dictionary]:
	var camps: Array[Dictionary] = []
	var ids := creeps.keys()
	ids.sort()
	for id: int in ids:
		var rec: Dictionary = creeps[id]
		var joined := false
		for c: Dictionary in camps:
			if Fixed.dist(c["pos"], rec["pos"]) <= 8 * Fixed.SCALE:
				c["power"] = int(c["power"]) + int(rec["power"])
				c["count"] = int(c["count"]) + 1
				joined = true
				break
		if not joined:
			camps.append({"pos": rec["pos"], "power": rec["power"], "count": 1})
	return camps
