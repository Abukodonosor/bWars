## Pathfinder layer 1 (extends nav_grid.gd): the A* search and string
## pulling of its result.
extends "nav_grid.gd"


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
