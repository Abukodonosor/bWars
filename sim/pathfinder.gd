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
##
## The pathfinder is an inheritance chain in sim/pathfinder/ (300-line rule):
## nav_grid (consts, state, grid, line of sight) <- nav_search (A*) <- this
## script (planning, path cache and sharing). Members resolve as before.
extends "pathfinder/nav_search.gd"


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
