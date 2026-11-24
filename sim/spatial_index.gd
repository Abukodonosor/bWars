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
	var x0 := _fdiv(p.x - r, cell)
	var x1 := _fdiv(p.x + r, cell)
	var y0 := _fdiv(p.y - r, cell)
	var y1 := _fdiv(p.y + r, cell)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var b: Variant = _buckets.get(_key(x, y) * 16 + layer)
			if b != null:
				out.append_array(b)
