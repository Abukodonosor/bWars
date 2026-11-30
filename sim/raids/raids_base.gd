## Raids, first layer (sim/raids.gd extends it): constants, the PlayerClock
## and Raid records, state, pressure settings, clocks, and picking targets,
## nests and spawn edges.
extends RefCounted

const Fixed = preload("../fixed.gd")
const GameData = preload("../game_data.gd")
const Entity = preload("../entity.gd")

const PRESSURES: Array[String] = ["off", "low", "normal", "high", "brutal"]
const NEUTRAL := -1
## Raiders re-check their target this often (staggered by id).
const RETARGET_TICKS := 10
## Kamikaze raiders blow up when this close to an enemy body (edge to edge).
const KAMIKAZE_REACH := Fixed.SCALE * 3 / 5
## Edge spawns start this far behind the target, away from the map centre.
const EDGE_DISTANCE := 60 * Fixed.SCALE
## Hazard units that move drive this far past their target.
const DRIVE_THROUGH := 60 * Fixed.SCALE


class PlayerClock:
	var next_tick: int = 0
	## Planned raid waiting for its launch tick, or empty.
	var pending: Dictionary = {}
	var raids_sent: int = 0
	var bosses_sent: int = 0

	func hash_into(h) -> void:
		h.add_int(next_tick)
		h.add_int(raids_sent)
		h.add_int(bosses_sent)
		h.add_int(int(pending.get("raid", 0)))
		h.add_int(int(pending.get("spawn_tick", 0)))


class Raid:
	var id: int
	var player: int
	var wave: String
	var kind: String
	var level: int
	var source: int = -1
	var target: int = -1
	var raiders: Array[int] = []

	func hash_into(h) -> void:
		h.add_int(id)
		h.add_int(player)
		h.add_str(wave)
		h.add_int(level)
		h.add_int(target)
		h.add_int(raiders.size())
		for r in raiders:
			h.add_int(r)


## Owner module, held weakly (neutral owns this; a strong back-reference
## would be a RefCounted cycle that leaks every World).
var neutral:
	get:
		return _neutral_ref.get_ref()
var _neutral_ref: WeakRef
## The match's pressure level comes from world.rules (match options: off,
## low, normal, high, brutal); raids also need a map (map_setup), so bare test
## worlds stay quiet.
var pressure: String:
	get:
		return str(world.rules.pressure)
var _clocks: Array[PlayerClock] = []
var _raids: Array[Raid] = []
var _raider_of: Dictionary = {}
var _next_raid := 1
var _started := false


func _init(owner_neutral) -> void:
	_neutral_ref = weakref(owner_neutral)


var world:
	get:
		return neutral.world


func rules() -> Dictionary:
	return world.data.raid_rules


## Match setting. Unknown names are ignored. Changing it mid-match keeps the
## current clocks; it applies from the next raid.
func set_pressure(p: String) -> void:
	if PRESSURES.has(p):
		world.rules.pressure = p


func enabled() -> bool:
	var r := rules()
	return not r.is_empty() and neutral.has_map and world.rules.raids_enabled() \
		and bool((r.get("pressure", {}) as Dictionary).get(pressure, {}).get("enabled", false))


func _pct(key: String) -> int:
	return int((rules()["pressure"] as Dictionary)[pressure].get(key, 100))


static func _ticks(seconds: Variant) -> int:
	return int(roundf(float(seconds) * Fixed.TICK_RATE))


# --- Queries (client, bots, tests) ---

func is_raider(e: Entity) -> bool:
	return e != null and _raider_of.has(e.id)


## Active raids: [{id, player, wave, kind, level, source, target, raiders}].
func raids() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r in _raids:
		out.append({"id": r.id, "player": r.player, "wave": r.wave, "kind": r.kind, "level": r.level,
			"source": r.source, "target": r.target, "raiders": r.raiders.duplicate()})
	return out


## The planned raid announced to `player`, or {} (same fields as raid_warning).
func pending(player: int) -> Dictionary:
	return _clocks[player].pending.duplicate() if player < _clocks.size() else {}


# --- Per tick ---

func _start() -> void:
	_started = true
	var first := _ticks(rules()["first_raid"]) * _pct("first_pct") / 100
	for p in world.players.size():
		var c := PlayerClock.new()
		c.next_tick = world.tick + first
		_clocks.append(c)


func _interval() -> int:
	var lo := _ticks(rules()["interval_min"])
	var hi := maxi(lo, _ticks(rules()["interval_max"]))
	return world.rng.range_int(lo, hi) * _pct("interval_pct") / 100


# --- Planning ---

## Where a raid on `player` goes: an expansion first (the one nearest a living
## raid nest), else the main base, else the player's building nearest the map
## centre. null when the player has no buildings.
func target_for(player: int) -> Entity:
	var bases: Array[Entity] = []
	var any: Array[Entity] = []
	for e: Entity in world.entities():
		if e.alive and e.kind == Entity.Kind.BUILDING and e.owner == player:
			any.append(e)
			if (world.data.buildings[e.type_id] as GameData.BuildingDef).is_dropoff():
				bases.append(e)
	if any.is_empty():
		return null
	var pool: Array[Entity] = bases.slice(1) if bases.size() > 1 else (bases if not bases.is_empty() else any)
	var nests := _living_nests()
	var best: Entity = null
	var best_d := 0
	for b in pool:
		var d: int = _nearest_dist(nests, b.position) if not nests.is_empty() else Fixed.dist(b.position, neutral.map_center)
		if best == null or d < best_d:
			best = b
			best_d = d
	return best


func _nearest_dist(list: Array[Entity], p: Vector2i) -> int:
	var best := -1
	for e in list:
		var d := Fixed.dist(e.position, p)
		if best < 0 or d < best:
			best = d
	return best


func _living_nests() -> Array[Entity]:
	var out: Array[Entity] = []
	for s: Dictionary in neutral.structures():
		var e: Entity = world.get_entity(int(s["id"]))
		if e != null and (world.data.buildings[e.type_id] as GameData.BuildingDef).has_tag("raid_nest"):
			out.append(e)
	return out


func _nearest_nest(nests: Array[Entity], types: Array, target: Entity) -> Entity:
	var best: Entity = null
	var best_d := 0
	for n in nests:
		if not types.has(n.type_id):
			continue
		var d := Fixed.dist(n.position, target.position)
		if best == null or d < best_d:
			best = n
			best_d = d
	return best


func _central(target: Entity) -> bool:
	var radius := Fixed.from_float(float(rules().get("center_threat_radius", 0.0)))
	return neutral.has_map and radius > 0 and Fixed.dist(target.position, neutral.map_center) <= radius


func _edge_behind(p: Vector2i) -> Vector2i:
	var c: Vector2i = neutral.map_center
	var dir := p - c
	if dir == Vector2i.ZERO:
		dir = Vector2i(0, -1000)
	var out := Fixed.step_toward(p, p + dir, EDGE_DISTANCE)
	if neutral.has_map:
		out = Vector2i(clampi(out.x, Fixed.SCALE, neutral.map_size.x - Fixed.SCALE),
			clampi(out.y, Fixed.SCALE, neutral.map_size.y - Fixed.SCALE))
	return out


## Eight-way compass word for where `from` lies seen from `at` (y grows south).
static func compass(at: Vector2i, from: Vector2i) -> String:
	var dx := from.x - at.x
	var dy := from.y - at.y
	var ns := "north" if dy < 0 else "south"
	var ew := "west" if dx < 0 else "east"
	if absi(dx) * 5 < absi(dy) * 2:
		return ns
	if absi(dy) * 5 < absi(dx) * 2:
		return ew
	return ns + ew


# --- Raiders ---
