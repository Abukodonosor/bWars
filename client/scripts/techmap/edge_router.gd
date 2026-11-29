## Orthogonal edge routes with rounded corners that never cross a node.
## Every edge leaves its source's right side into a trunk (a vertical lane
## in the gap right of the source column, shared by all edges of that
## source, so they read as one bundle), runs along a half-row channel (the
## free strip between two grid rows), drops down an entry lane left of the
## target column and enters the target's left side. Neighbouring columns
## skip the channel. Pure geometry: same rects, same routes.
##
##   var r := EdgeRouter.new(); r.prepare(rects, cols, cell, node_size, edges)
##   var route := r.route(from_id, to_id) -> {"pts", "mid"}
extends RefCounted

const CORNER := 10.0

var _rects: Dictionary = {}
var _col: Dictionary = {}
var _cell := Vector2(190, 128)
var _size := Vector2(120, 100)
## id -> fraction of the column gap for its trunk / entry lane.
var _trunk: Dictionary = {}
var _entry: Dictionary = {}


func prepare(rects: Dictionary, cols: Dictionary, cell: Vector2, node_size: Vector2, edges: Array) -> void:
	_rects = rects
	_col = cols
	_cell = cell
	_size = node_size
	_trunk = _slots(edges, "from", 0.18, 0.32)
	_entry = _slots(edges, "to", 0.62, 0.24)


## Spreads the sources (or targets) of one column over [base, base + span]
## of the gap, top to bottom, so two bundles never share a lane.
func _slots(edges: Array, end: String, base: float, span: float) -> Dictionary:
	var per_col := {}
	for e: Dictionary in edges:
		var id: String = e[end]
		if not _rects.has(id):
			continue
		var c: int = _col.get(id, 0)
		if not per_col.has(c):
			per_col[c] = []
		if not (per_col[c] as Array).has(id):
			(per_col[c] as Array).append(id)
	var out := {}
	for c: int in per_col:
		var ids: Array = per_col[c]
		ids.sort_custom(func(a: String, b: String) -> bool:
			var ya: float = (_rects[a] as Rect2).position.y
			var yb: float = (_rects[b] as Rect2).position.y
			return ya < yb or (ya == yb and a < b))
		for i in ids.size():
			out[ids[i]] = base + span * (float(i) / maxf(1.0, ids.size() - 1.0) if ids.size() > 1 else 0.5)
	return out


func route(from: String, to: String) -> Dictionary:
	var a: Rect2 = _rects[from]
	var b: Rect2 = _rects[to]
	var gap := _cell.x - _size.x
	var ay := a.get_center().y
	var by := b.get_center().y
	var tx := a.end.x + gap * float(_trunk.get(from, 0.3))
	var raw := PackedVector2Array([Vector2(a.end.x, ay), Vector2(tx, ay)])
	var next_col := int(_col.get(to, 0)) == int(_col.get(from, 0)) + 1
	if next_col:
		raw.append(Vector2(tx, by))
	else:
		var row_gap := _cell.y - _size.y
		var ch := b.position.y - row_gap / 2.0 if by >= ay else b.end.y + row_gap / 2.0
		var ex := b.position.x - gap + gap * float(_entry.get(to, 0.7))
		raw.append(Vector2(tx, ch))
		raw.append(Vector2(ex, ch))
		raw.append(Vector2(ex, by))
	raw.append(Vector2(b.position.x, by))
	return {"pts": _rounded(_clean(raw)), "mid": _mid(raw)}


## Drops zero-length and collinear points (straight runs stay one segment).
static func _clean(p: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array([p[0]])
	for i in range(1, p.size()):
		if p[i].distance_to(out[out.size() - 1]) < 0.5:
			continue
		if out.size() >= 2:
			var d0 := (out[out.size() - 1] - out[out.size() - 2]).normalized()
			var d1 := (p[i] - out[out.size() - 1]).normalized()
			if d0.is_equal_approx(d1):
				out[out.size() - 1] = p[i]
				continue
		out.append(p[i])
	return out


## Replaces every corner by a short quadratic arc.
static func _rounded(p: PackedVector2Array) -> PackedVector2Array:
	if p.size() < 3:
		return p
	var out := PackedVector2Array([p[0]])
	for i in range(1, p.size() - 1):
		var c := p[i]
		var din := c - p[i - 1]
		var dout := p[i + 1] - c
		var r := minf(CORNER, minf(din.length(), dout.length()) / 2.0)
		var s := c - din.normalized() * r
		var e := c + dout.normalized() * r
		for k in 5:
			var t := k / 4.0
			out.append(s.lerp(c, t).lerp(c.lerp(e, t), t))
	out.append(p[p.size() - 1])
	return out


## Label anchor: the middle of the longest straight run.
static func _mid(p: PackedVector2Array) -> Vector2:
	var best := 0
	var best_len := -1.0
	for i in p.size() - 1:
		var l := p[i].distance_to(p[i + 1])
		if l > best_len:
			best_len = l
			best = i
	return (p[best] + p[best + 1]) / 2.0
