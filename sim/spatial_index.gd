## Uniform-grid bucket index over entities, rebuilt once per tick.
##
## Buckets are filled in entity-id order and queried in a fixed cell order,
## so the candidate lists (and everything decided from them) are
## deterministic. Positions move during a tick after the rebuild, so callers
## pad query radii by the most a unit can move in one tick and always test
## the entity's current position.
extends RefCounted

var cell: int
var _buckets := {}
## Largest radius of anything inserted since the last clear.
var max_radius := 0


func _init(cell_size: int) -> void:
	cell = cell_size


func clear() -> void:
	_buckets.clear()
	max_radius = 0


static func _fdiv(a: int, b: int) -> int:
	return a / b if a >= 0 else -((-a + b - 1) / b)


static func _key(x: int, y: int) -> int:
	return (y << 32) + (x & 0xFFFFFFFF)


## `layer` splits independent sets that share one index (owner, air/ground):
## queries only ever see the layer they ask for.
func insert(e, layer: int) -> void:
	var k := _key(_fdiv(e.position.x, cell), _fdiv(e.position.y, cell)) * 16 + layer
	var b: Array = _buckets.get(k, [])
	if b.is_empty():
		_buckets[k] = b
	b.append(e)
	if e.radius > max_radius:
		max_radius = e.radius


## Appends to `out` every entity of `layer` in cells overlapping the square
## of half-size `r` around `p`.
func query(p: Vector2i, r: int, layer: int, out: Array) -> void:
	var c := cell
	var ax := p.x - r
	var bx := p.x + r
	var ay := p.y - r
	var by := p.y + r
	# Inlined floor division (hot path).
	var x0 := ax / c if ax >= 0 else -((-ax + c - 1) / c)
	var x1 := bx / c if bx >= 0 else -((-bx + c - 1) / c)
	var y0 := ay / c if ay >= 0 else -((-ay + c - 1) / c)
	var y1 := by / c if by >= 0 else -((-by + c - 1) / c)
	var y := y0
	while y <= y1:
		var row := y << 32
		var x := x0
		while x <= x1:
			var b: Variant = _buckets.get((row + (x & 0xFFFFFFFF)) * 16 + layer)
			if b != null:
				out.append_array(b)
			x += 1
		y += 1


## Inserts `e` into every cell its square of half-size `reach` overlaps, so
## at() answers "what could touch this point" with a single lookup. Used for
## static obstacles, which are few, large and rarely change.
func insert_area(e, reach: int) -> void:
	var lo := Vector2i(_fdiv(e.position.x - reach, cell), _fdiv(e.position.y - reach, cell))
	var hi := Vector2i(_fdiv(e.position.x + reach, cell), _fdiv(e.position.y + reach, cell))
	for y in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			var k := _key(x, y) * 16
			var b: Array = _buckets.get(k, [])
			if b.is_empty():
				_buckets[k] = b
			b.append(e)
	if e.radius > max_radius:
		max_radius = e.radius


## Entities inserted with insert_area whose area covers `p`, or null.
func at(p: Vector2i) -> Variant:
	var c := cell
	var x := p.x / c if p.x >= 0 else -((-p.x + c - 1) / c)
	var y := p.y / c if p.y >= 0 else -((-p.y + c - 1) / c)
	return _buckets.get(((y << 32) + (x & 0xFFFFFFFF)) * 16)


## Bucket of one cell (cell coordinates) and layer, or null.
func bucket(cx: int, cy: int, layer: int) -> Variant:
	return _buckets.get(_key(cx, cy) * 16 + layer)
