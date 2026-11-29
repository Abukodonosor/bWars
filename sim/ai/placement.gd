## Where the bot puts buildings: rings of candidate spots around a base,
## ranked by closeness to an anchor (behind the base for production, toward
## the enemy for towers), skipping the mining lanes between a town hall and
## its resource nodes and keeping a walking gap between buildings.
## Each call checks a bounded number of spots (the sim's placement test scans
## every entity), so it never spikes a tick.
extends RefCounted

const Fixed = preload("../fixed.gd")
const GameData = preload("../game_data.gd")
const Entity = preload("../entity.gd")

## Spots checked per call.
const CHECKS_PER_CALL := 28
## World units kept free around buildings (lanes for walking).
const GAP := 1500
## Mining lane half-width beyond the footprint (fixed-point).
const LANE := 2500
const RINGS := [6, 8, 10, 12, 14, 16, 18, 21, 24]
const ANGLES := 24

## Spots that failed (keyed by base and position); cleared now and then
## because buildings die and free their ground.
var _bad: Dictionary = {}
var _bad_tick := 0


## A free spot for `type_id` near `base`, nearest to `anchor` first, or
## null. `planned` holds [pos, half_extents] of sites ordered but not laid.
func find(world, player: int, type_id: String, base: Vector2i, anchor: Vector2i, nodes: Array,
		planned: Array, rings: Array = RINGS) -> Variant:
	if world.tick - _bad_tick > 120 * Fixed.TICK_RATE:
		_bad.clear()
		_bad_tick = world.tick
	var def: GameData.BuildingDef = world.data.buildings.get(type_id)
	if def == null:
		return null
	var cands: Array = []
	for r: int in rings:
		for i in ANGLES:
			var ang := i * Fixed.ANGLE_FULL / ANGLES
			var p := base + Vector2i(Fixed.cos_of(ang) * r * Fixed.SCALE / Fixed.TRIG_ONE,
				Fixed.sin_of(ang) * r * Fixed.SCALE / Fixed.TRIG_ONE)
			cands.append([Fixed.dist(p, anchor) + r * 200, p])
	cands.sort_custom(func(a: Array, b: Array) -> bool:
		return a[0] < b[0] or (a[0] == b[0] and (a[1].x < b[1].x or (a[1].x == b[1].x and a[1].y < b[1].y))))
	var checks := 0
	for c: Array in cands:
		var p: Vector2i = c[1]
		var key := "%s|%d|%d" % [type_id, p.x, p.y]
		if _bad.has(key):
			continue
		if not _clear_of_lanes(p, def.half_extents, base, nodes) or not _clear_of(world, player, p, def.half_extents, planned):
			_bad[key] = true
			continue
		checks += 1
		if world.placement_error(type_id, p, player).is_empty():
			return p
		_bad[key] = true
		if checks >= CHECKS_PER_CALL:
			return null
	return null


static func _clear_of_lanes(p: Vector2i, h: Vector2i, base: Vector2i, nodes: Array) -> bool:
	var reach := maxi(h.x, h.y) + LANE
	for n: Entity in nodes:
		if _seg_dist(p, base, n.position) < reach + n.radius:
			return false
	return true


## A gap of GAP around own buildings and planned sites, so lanes stay open.
static func _clear_of(world, player: int, p: Vector2i, h: Vector2i, planned: Array) -> bool:
	for e: Entity in world.entities():
		if e.alive and e.kind == Entity.Kind.BUILDING and e.owner == player:
			if absi(p.x - e.position.x) < h.x + e.half_extents.x + GAP \
					and absi(p.y - e.position.y) < h.y + e.half_extents.y + GAP:
				return false
	for pl: Array in planned:
		var q: Vector2i = pl[0]
		var qh: Vector2i = pl[1]
		if absi(p.x - q.x) < h.x + qh.x + GAP and absi(p.y - q.y) < h.y + qh.y + GAP:
			return false
	return true


## Distance from point p to segment a-b (fixed-point).
static func _seg_dist(p: Vector2i, a: Vector2i, b: Vector2i) -> int:
	var abx := b.x - a.x
	var aby := b.y - a.y
	var len2 := abx * abx + aby * aby
	if len2 == 0:
		return Fixed.dist(p, a)
	var t := ((p.x - a.x) * abx + (p.y - a.y) * aby) * 1000 / len2
	t = clampi(t, 0, 1000)
	return Fixed.dist(p, Vector2i(a.x + abx * t / 1000, a.y + aby * t / 1000))
