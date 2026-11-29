## Ground pathing: a walkability grid (terrain + building/resource footprints),
## grid line-of-sight, A* with string-pulled paths, a path cache and path
## sharing for groups, and a per-tick work budget.
##
## Everything is integer math over cells, so results are identical on every
## machine. Paths are deterministic functions of (grid, cache contents, request
## order), and the cache only ever holds results computed earlier in the same
## match, so two runs fed the same commands make identical decisions.
##
## Two modes:
## - bounded: a map's terrain grid is installed (set_terrain); nav cells
##   subdivide terrain cells down to ~1 world unit, outside the map is blocked.
## - open: no terrain (tests, sandboxes); the plane is walkable everywhere
##   except footprints, and A* searches a window around start and goal.
extends RefCounted

const Fixed = preload("fixed.gd")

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


func walkable_at(p: Vector2i) -> bool:
	var c := cell_of(p)
	return walkable(c.x, c.y)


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


# --- Planning ---

## Plans a ground path from `from` toward `goal`. Returns null when over this
## tick's budget (ask again next tick), else {"points": Array[Vector2i]
## (waypoints after `from`), "complete": bool (the last point is `goal`)}.
## A blocked or unreachable goal yields the reachable point nearest to it.
func plan(from: Vector2i, goal: Vector2i) -> Variant:
	if budget <= 0:
		return null
	plans += 1
	var goal_cell := cell_of(goal)
	var goal_ok := walkable(goal_cell.x, goal_cell.y)
	if goal_ok and los(from, goal):
		return {"points": [goal] as Array[Vector2i], "complete": true}
	var target_cell := goal_cell
	if not goal_ok:
		var near: Variant = _nearest_walkable(goal_cell, goal, from)
		if near == null:
			return {"points": [] as Array[Vector2i], "complete": false}
		target_cell = near
	var shared: Variant = _join_shared(from, goal, target_cell, goal_ok)
	if shared != null:
		joins += 1
		return shared
	var start_cell := cell_of(from)
	var key := _pair_key(start_cell, target_cell)
	var res: Array
	if _cache.has(key):
		cache_hits += 1
		res = _cache[key]
	else:
		res = _search(start_cell, target_cell)
		if _cache.size() >= CACHE_LIMIT:
			_cache.clear()
		_cache[key] = res
		if res[1]:
			_remember_shared(target_cell, res[0])
	var pts: Array[Vector2i] = (res[0] as Array[Vector2i]).duplicate()
	var reached: bool = res[1]
	# The cached path starts at the start cell's centre; drop it when the
	# unit can see the next point anyway.
	if pts.size() > 1 and los(from, pts[1]):
		pts.remove_at(0)
	var complete := reached and goal_ok
	if complete and not pts.is_empty():
		pts[pts.size() - 1] = goal
	return {"points": pts, "complete": complete}


func _pair_key(a: Vector2i, b: Vector2i) -> int:
	return ((a.x & 0xFFFF) << 48) | ((a.y & 0xFFFF) << 32) | ((b.x & 0xFFFF) << 16) | (b.y & 0xFFFF)


func _region_key(c: Vector2i) -> int:
	return _key(_fdiv(c.x, SHARE_REGION), _fdiv(c.y, SHARE_REGION))


func _remember_shared(target_cell: Vector2i, pts: Array) -> void:
	if pts.size() < 2:
		return
	var rk := _region_key(target_cell)
	var list: Array = _shared.get(rk, [])
	list.push_front(pts)
	if list.size() > SHARE_PER_REGION:
		list.pop_back()
	_shared[rk] = list


## Group moves: a unit near the start of a path another unit already planned
## to the same goal region hops onto it (a few LOS checks instead of a full
## search), then leaves it for its own goal near the end.
func _join_shared(from: Vector2i, goal: Vector2i, target_cell: Vector2i, goal_ok: bool) -> Variant:
	var list: Array = _shared.get(_region_key(target_cell), [])
	var end_point := goal if goal_ok else center(target_cell)
	for p: Array in list:
		var last := p.size() - 1
		var j := -1
		for k in range(mini(SHARE_JOIN_LOOKAHEAD, last), -1, -1):
			if los(from, p[k]):
				j = k
				break
		if j < 0:
			continue
		for e in [last, last - 1]:
			if e < j:
				continue
			if p[e] == end_point or los(p[e], end_point):
				var pts: Array[Vector2i] = []
				for i in range(j, e + 1):
					pts.append(p[i])
				if pts.is_empty() or pts[pts.size() - 1] != end_point:
					pts.append(end_point)
				return {"points": pts, "complete": goal_ok}
	return null


## Walkable cell closest to `goal` (ties: closest to `prefer`) within a few
## rings of `c`, or null when none. (A flag, not a sentinel cell: Vector2i
## is 32-bit, so a "1 << 40" marker silently became cell (0, 0).)
func _nearest_walkable(c: Vector2i, goal: Vector2i, prefer: Vector2i) -> Variant:
	var found := false
	var best := Vector2i.ZERO
	var best_d := 0
	var best_p := 0
	for r in range(1, NEAREST_RINGS + 1):
		for y in range(c.y - r, c.y + r + 1):
			var edge := y == c.y - r or y == c.y + r
			var xstep := 1 if edge else 2 * r
			var x := c.x - r
			while x <= c.x + r:
				if walkable(x, y):
					var p := center(Vector2i(x, y))
					var d := _d2(p, goal)
					var dp := _d2(p, prefer)
					if not found or d < best_d or (d == best_d and dp < best_p):
						found = true
						best = Vector2i(x, y)
						best_d = d
						best_p = dp
				x += xstep
		if found:
			return best
	return null


static func _d2(a: Vector2i, b: Vector2i) -> int:
	var dx := a.x - b.x
	var dy := a.y - b.y
	return dx * dx + dy * dy


## A* from start_cell to target_cell (8-connected, no corner cutting, octile
## costs 10/14, bucket open list). Returns [smoothed points from the start
## cell's centre, reached]. Unreachable targets give the path to the explored
## cell nearest the target.
func _search(start_cell: Vector2i, target_cell: Vector2i) -> Array:
	searches += 1
	var ox := 0
	var oy := 0
	var ww := width
	var wh := height
	var walk := _walk
	if not bounded:
		ox = mini(start_cell.x, target_cell.x) - WINDOW_MARGIN
		oy = mini(start_cell.y, target_cell.y) - WINDOW_MARGIN
		ww = absi(start_cell.x - target_cell.x) + 2 * WINDOW_MARGIN + 1
		wh = absi(start_cell.y - target_cell.y) + 2 * WINDOW_MARGIN + 1
		walk = PackedByteArray()
		walk.resize(ww * wh)
		walk.fill(1)
		for k: int in _block_open:
			var kx := k & 0xFFFFFFFF
			if kx >= 1 << 31:
				kx -= 1 << 32
			var ky := (k - (k & 0xFFFFFFFF)) >> 32
			var lx := kx - ox
			var ly := ky - oy
			if lx >= 0 and ly >= 0 and lx < ww and ly < wh:
				walk[ly * ww + lx] = 0
	var n := ww * wh
	if _stamp.size() < n:
		_stamp.resize(n)
		_closed.resize(n)
		_g.resize(n)
		_parent.resize(n)
		_stamp.fill(0)
		_closed.fill(0)
	_search_id += 1
	var sid := _search_id
	var sx := start_cell.x - ox
	var sy := start_cell.y - oy
	var tx := target_cell.x - ox
	var ty := target_cell.y - oy
	if sx < 0 or sy < 0 or sx >= ww or sy >= wh:
		return [[] as Array[Vector2i], false]
	var si := sy * ww + sx
	var ti := ty * ww + tx
	_stamp[si] = sid
	_g[si] = 0
	_parent[si] = -1
	var best := si
	var best_h := _octile(sx, sy, tx, ty)
	var f0 := best_h
	_push(f0, si)
	var cur := f0
	var max_f := f0
	var expansions := 0
	var found := false
	while true:
		while cur <= max_f and (_buckets[cur] as Array).is_empty():
			cur += 1
		if cur > max_f:
			break
		var i: int = (_buckets[cur] as Array).pop_back()
		if _closed[i] == sid:
			continue
		_closed[i] = sid
		if i == ti:
			found = true
			break
		expansions += 1
		if expansions > MAX_EXPANSIONS:
			break
		var x := i % ww
		var y := i / ww
		var gi := _g[i]
		for d in 8:
			var nx := x + _DX[d]
			var ny := y + _DY[d]
			if nx < 0 or ny < 0 or nx >= ww or ny >= wh:
				continue
			var ni := ny * ww + nx
			if walk[ni] == 0 or _closed[ni] == sid:
				continue
			if d >= 4 and (walk[y * ww + nx] == 0 or walk[ny * ww + x] == 0):
				continue
			var ng := gi + _COST[d]
			if _stamp[ni] == sid and _g[ni] <= ng:
				continue
			_stamp[ni] = sid
			_g[ni] = ng
			_parent[ni] = i
			var h := _octile(nx, ny, tx, ty)
			if h < best_h:
				best = ni
				best_h = h
			var f := ng + h
			_push(f, ni)
			if f < cur:
				cur = f
			if f > max_f:
				max_f = f
	budget -= expansions * 2
	for b in range(0, max_f + 1):
		(_buckets[b] as Array).clear()
	var end := ti if found else best
	var cells: Array[Vector2i] = []
	var i := end
	while i != -1:
		cells.append(Vector2i(i % ww + ox, i / ww + oy))
		i = _parent[i] if i != si else -1
	cells.reverse()
	return [_smooth(cells), found]


func _push(f: int, i: int) -> void:
	while _buckets.size() <= f:
		_buckets.append([])
	(_buckets[f] as Array).append(i)


static func _octile(x: int, y: int, tx: int, ty: int) -> int:
	var dx := absi(x - tx)
	var dy := absi(y - ty)
	return 10 * maxi(dx, dy) + 4 * mini(dx, dy)


## Keeps only turning cells, then string-pulls: from each anchor, jump to the
## furthest following point still in line of sight. Output starts at the
## first cell's centre (the anchor) and ends at the last cell's centre.
func _smooth(cells: Array[Vector2i]) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if cells.is_empty():
		return out
	var corners: Array[Vector2i] = [cells[0]]
	for i in range(1, cells.size() - 1):
		var d0 := cells[i] - cells[i - 1]
		var d1 := cells[i + 1] - cells[i]
		if d0 != d1:
			corners.append(cells[i])
	if cells.size() > 1:
		corners.append(cells[cells.size() - 1])
	var pts: Array[Vector2i] = []
	for c in corners:
		pts.append(center(c))
	out.append(pts[0])
	var anchor := pts[0]
	var i := 1
	while i < pts.size():
		var j := i
		var k := i + 1
		while k < pts.size() and los(anchor, pts[k]):
			j = k
			k += 1
		out.append(pts[j])
		anchor = pts[j]
		i = j + 1
	return out
