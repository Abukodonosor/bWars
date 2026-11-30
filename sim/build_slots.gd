## Builder spots around a construction site (construction.gd): candidates
## on the real footprint's edge, pushed out by the worker's radius plus a
## small gap, one worker-width apart along the perimeter, so builders stand
## side by side (touching, never overlapping) and never inside the footprint.
## A worker takes the free spot nearest to where it stands, so it works from
## the side it came from instead of walking around; one already touching the
## edge builds from where it is when that spot is free. Integer math only.
extends RefCounted

const Fixed = preload("fixed.gd")
const Entity = preload("entity.gd")

## Gap between the footprint edge and a builder's body.
const GAP := Fixed.SCALE / 10


static func pick(site: Entity, u: Entity, slot: int) -> Vector2i:
	var taken: Array[Vector2i] = []
	for i in site.build_slots.size():
		if i != slot and site.build_slots[i] >= 0 and site.build_slot_at[i] != Vector2i.ZERO:
			taken.append(site.build_slot_at[i])
	var spacing := 2 * u.radius + GAP
	# Already at the wall (outside it, touching): build from here when free.
	var edge := _edge_dist(site, u.position)
	if edge >= u.radius and edge <= u.radius + 2 * GAP and _free(u.position, taken, spacing):
		return u.position
	var best := Vector2i.ZERO
	var best_d := -1
	for p in candidates(site, u.radius):
		if not _free(p, taken, spacing):
			continue
		var d := Fixed.dist(p, u.position)
		if best_d < 0 or d < best_d:
			best = p
			best_d = d
	return best if best_d >= 0 else site.position + Vector2i(0, site.radius + u.radius + GAP)


static func _free(p: Vector2i, taken: Array[Vector2i], spacing: int) -> bool:
	for q in taken:
		if Fixed.dist(p, q) < spacing:
			return false
	return true


## Distance from `p` to the footprint (rectangle, or circle without one).
static func _edge_dist(site: Entity, p: Vector2i) -> int:
	var h := site.half_extents
	if h == Vector2i.ZERO:
		return maxi(0, Fixed.dist(p, site.position) - site.radius)
	var dx := maxi(0, absi(p.x - site.position.x) - h.x)
	var dy := maxi(0, absi(p.y - site.position.y) - h.y)
	return Fixed.dist(Vector2i.ZERO, Vector2i(dx, dy))


## Spots on the rectangle that is the footprint grown by the worker's
## radius + GAP, every worker-width along its perimeter.
static func candidates(site: Entity, worker_radius: int) -> Array[Vector2i]:
	var h := site.half_extents if site.half_extents != Vector2i.ZERO else Vector2i(site.radius, site.radius)
	var off := worker_radius + GAP
	var ex := h.x + off
	var ey := h.y + off
	var step := maxi(Fixed.SCALE / 4, 2 * worker_radius + GAP)
	var out: Array[Vector2i] = []
	# Four sides, corners included once each.
	var sides := [[Vector2i(-ex, ey), Vector2i(ex, ey)], [Vector2i(ex, ey), Vector2i(ex, -ey)],
		[Vector2i(ex, -ey), Vector2i(-ex, -ey)], [Vector2i(-ex, -ey), Vector2i(-ex, ey)]]
	for side in sides:
		var a: Vector2i = side[0]
		var b: Vector2i = side[1]
		var length := Fixed.dist(a, b)
		var n := maxi(1, length / step)
		for k in n:
			out.append(site.position + a + (b - a) * k / n)
	return out
