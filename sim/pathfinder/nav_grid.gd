## Pathfinder layer 0 (base of the chain ending in sim/pathfinder.gd):
## constants, state, the walkability grid, footprints and line of sight.
extends RefCounted


const Fixed = preload("res://sim/fixed.gd")

## Nav cell size when there is no terrain, and the target size when
## subdividing terrain cells (1 world unit).
const OPEN_CELL := Fixed.SCALE
## Footprints block cells whose centre is within radius + CLEARANCE, so path
## centrelines keep a typical unit (radius 0.5) off the footprint edge.
const CLEARANCE := Fixed.SCALE / 2
## Open mode: cells of slack around the start/goal bounding box.
const WINDOW_MARGIN := 24
## Hard cap on A* expansions per search (open mode windows can be large).
const MAX_EXPANSIONS := 40000
## Work units (A* expansions + LOS cell steps) allowed per tick. Requests over
## budget wait for the next tick, so a 400-unit command costs a few ticks of
## spread-out work instead of one long spike.
const WORK_PER_TICK := 6000
## Rings searched for the nearest walkable cell around a blocked goal.
const NEAREST_RINGS := 12
## Paths remembered per goal region for sharing, and region size in cells.
const SHARE_PER_REGION := 4
const SHARE_REGION := 4
## Join a shared path at most this many waypoints in.
const SHARE_JOIN_LOOKAHEAD := 3
const CACHE_LIMIT := 512
## Plans requested so far (path overlay: repaths per second; not hashed).
var plans := 0
const _CHANGE_LOG := 32

const _DX: Array[int] = [1, -1, 0, 0, 1, 1, -1, -1]
const _DY: Array[int] = [0, 0, 1, -1, 1, -1, 1, -1]
const _COST: Array[int] = [10, 10, 10, 10, 14, 14, 14, 14]

var cell: int = OPEN_CELL
var bounded := false
var width := 0
var height := 0
## Bumps whenever some cell becomes blocked: paths computed before may cross
## it. (Unblocking never invalidates a path, it only clears the cache.)
var version := 0
## Work left this tick; may go negative (one request always completes).
var budget := WORK_PER_TICK
## Stats for benchmarks/tests.
var searches := 0
var joins := 0
var cache_hits := 0

var _terrain := PackedByteArray()  # bounded: 1 = terrain lets ground units in
var _block := PackedInt32Array()   # bounded: footprints covering each cell
var _walk := PackedByteArray()     # bounded: terrain and no footprint
var _block_open := {}              # open: cell key -> footprint count
## [[version, Rect2i in fixed-point, opened]] of cells that became blocked
## (opened false) or that a removed building freed (opened true).
var _changes: Array = []
var _cache := {}
var _shared := {}

# A* scratch, reused between searches (stamps avoid clearing).
var _stamp := PackedInt32Array()
var _closed := PackedInt32Array()
var _g := PackedInt32Array()
var _parent := PackedInt32Array()
var _search_id := 0
var _buckets: Array = []


func setup_terrain(tw: int, th: int, tcell: int, passable: PackedByteArray) -> void:
	var k := maxi(1, tcell / OPEN_CELL)
	cell = tcell / k
	bounded = true
	width = tw * k
	height = th * k
	_terrain.resize(width * height)
	_block.resize(width * height)
	_block.fill(0)
	_walk.resize(width * height)
	for y in height:
		for x in width:
			var t := passable[(y / k) * tw + x / k]
			_terrain[y * width + x] = t
			_walk[y * width + x] = t
	_block_open.clear()
	_changed(Rect2i(0, 0, width * cell, height * cell))


func begin_tick() -> void:
	budget = WORK_PER_TICK


func has_budget() -> bool:
	return budget > 0


# --- Grid ---

static func _fdiv(a: int, b: int) -> int:
	return a / b if a >= 0 else -((-a + b - 1) / b)


func cell_of(p: Vector2i) -> Vector2i:
	return Vector2i(_fdiv(p.x, cell), _fdiv(p.y, cell))


func center(c: Vector2i) -> Vector2i:
	return Vector2i(c.x * cell + cell / 2, c.y * cell + cell / 2)


static func _key(x: int, y: int) -> int:
	return (y << 32) + (x & 0xFFFFFFFF)


func walkable(cx: int, cy: int) -> bool:
	if bounded:
		if cx < 0 or cy < 0 or cx >= width or cy >= height:
			return false
		return _walk[cy * width + cx] == 1
	return not _block_open.has(_key(cx, cy))


## A removed building or resource freed its cells: paths planned before it
## may now have a much shorter way (a log across a ford), so they replan.
## Not used for unit footprints, which come and go every tick.
func opened(pos: Vector2i, radius: int, half: Vector2i) -> void:
	var ext := Vector2i(radius, radius) if half == Vector2i.ZERO else half
	var r := ext + Vector2i(CLEARANCE, CLEARANCE)
	_changed(Rect2i(pos - r, r * 2), true)


## Adds (delta 1) or removes (delta -1) a circular footprint.
func block_circle(pos: Vector2i, radius: int, delta: int) -> void:
	block_shape(pos, radius, Vector2i.ZERO, delta)


## Adds or removes a footprint: a rectangle of `half` extents when non-zero,
## else a circle of `radius`. Cells whose centre is within CLEARANCE of the
## shape are blocked.
func block_shape(pos: Vector2i, radius: int, half: Vector2i, delta: int) -> void:
	var ext := Vector2i(radius, radius) if half == Vector2i.ZERO else half
	var reach := CLEARANCE if half != Vector2i.ZERO else radius + CLEARANCE
	var lo := cell_of(pos - ext - Vector2i(CLEARANCE, CLEARANCE))
	var hi := cell_of(pos + ext + Vector2i(CLEARANCE, CLEARANCE))
	var newly_blocked := false
	for cy in range(lo.y, hi.y + 1):
		for cx in range(lo.x, hi.x + 1):
			var c := center(Vector2i(cx, cy))
			var dx := c.x - pos.x
			var dy := c.y - pos.y
			if half != Vector2i.ZERO:
				# Distance from the cell centre to the rectangle.
				dx = maxi(absi(dx) - half.x, 0)
				dy = maxi(absi(dy) - half.y, 0)
			if dx * dx + dy * dy >= reach * reach:
				continue
			if bounded:
				if cx < 0 or cy < 0 or cx >= width or cy >= height:
					continue
				var i := cy * width + cx
				_block[i] += delta
				var was := _walk[i]
				_walk[i] = 1 if _block[i] <= 0 and _terrain[i] == 1 else 0
				newly_blocked = newly_blocked or (was == 1 and _walk[i] == 0)
			else:
				var k := _key(cx, cy)
				var n: int = _block_open.get(k, 0) + delta
				if n <= 0:
					_block_open.erase(k)
				else:
					newly_blocked = newly_blocked or not _block_open.has(k)
					_block_open[k] = n
	_cache.clear()
	_shared.clear()
	if newly_blocked:
		var r := ext + Vector2i(CLEARANCE, CLEARANCE)
		_changed(Rect2i(pos - r, r * 2))


func _changed(r: Rect2i, opened := false) -> void:
	version += 1
	_changes.append([version, r, opened])
	if _changes.size() > _CHANGE_LOG:
		_changes.pop_front()
	_cache.clear()
	_shared.clear()


# --- Line of sight ---

## True when the straight segment a->b crosses only walkable cells (the start
## cell is exempt, so units standing on a footprint edge can still leave).
## Integer grid traversal; touching a cell corner needs both side cells free.
func los(a: Vector2i, b: Vector2i) -> bool:
	var c := cell_of(a)
	var e := cell_of(b)
	var cx := c.x
	var cy := c.y
	var dx := b.x - a.x
	var dy := b.y - a.y
	var sx := 1 if dx > 0 else (-1 if dx < 0 else 0)
	var sy := 1 if dy > 0 else (-1 if dy < 0 else 0)
	var adx := absi(dx)
	var ady := absi(dy)
	# Distance along each axis to the next cell boundary.
	var tx := ((cx + 1) * cell - a.x) if sx > 0 else (a.x - cx * cell)
	var ty := ((cy + 1) * cell - a.y) if sy > 0 else (a.y - cy * cell)
	var steps := absi(e.x - cx) + absi(e.y - cy) + 2
	budget -= steps
	while (cx != e.x or cy != e.y) and steps > 0:
		steps -= 1
		var lhs := tx * ady
		var rhs := ty * adx
		if sy == 0 or (sx != 0 and lhs < rhs):
			cx += sx
			tx += cell
		elif sx == 0 or lhs > rhs:
			cy += sy
			ty += cell
		else:
			if not walkable(cx + sx, cy) or not walkable(cx, cy + sy):
				return false
			cx += sx
			cy += sy
			tx += cell
			ty += cell
		if not walkable(cx, cy):
			return false
	return true


## Whether a path computed at nav version `since` is still clear from `pos`
## along `pts[from_index..]`. Only segments near cells blocked since then are
## re-traced, so placing one building does not re-check every path on the map.
func path_still_clear(since: int, pos: Vector2i, pts: Array[Vector2i], from_index: int) -> bool:
	if since == version:
		return true
	if _changes.is_empty() or _changes[0][0] > since + 1:
		return false
	var a := pos
	for i in range(from_index, pts.size()):
		var b := pts[i]
		var seg := Rect2i(mini(a.x, b.x), mini(a.y, b.y), absi(a.x - b.x) + 1, absi(a.y - b.y) + 1)
		for ch: Array in _changes:
			if ch[0] > since and ch[2]:
				return false
			if ch[0] > since and seg.intersects(ch[1]):
				if not los(a, b):
					return false
				break
		a = b
	return true
