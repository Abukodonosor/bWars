## Line data for drawing a unit's current order and shift-queue (SC2
## waypoints), and a building's rally route (same look, numbered). Pure so it can be tested headless; the renderer only turns
## these points into meshes.
extends RefCounted

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Fixed = preload("res://sim/fixed.gd")

## Marker/segment kind per order. Colours live with the renderer.
const KIND_BY_ORDER := {
	Entity.Order.MOVE: "move",
	Entity.Order.ATTACK_MOVE: "attack",
	Entity.Order.ATTACK: "attack",
	Entity.Order.GATHER: "gather",
	Entity.Order.BUILD: "build",
	Entity.Order.MUTATE: "mutate",
	Entity.Order.ENTER_TUNNEL: "tunnel",
}

const COLORS := {
	"move": Color("4dff5e"),
	"attack": Color("ff4a3a"),
	"gather": Color("ffd84a"),
	"build": Color("4aa8ff"),
	"mutate": Color("d27bff"),
	"tunnel": Color("3ee0d0"),
	"follow": Color("8fe0ff"),
}


## [{"pos": Vector2i, "kind": String}] starting at the unit (kind "start"),
## then the active order's target, then each queued order's target.
## Empty when the unit has nothing to show.
static func waypoints(world: World, u: Entity) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if u != null and u.kind == Entity.Kind.BUILDING:
		return rally_points(world, u)
	if u == null or u.hidden or u.order == Entity.Order.IDLE:
		return out
	out.append({"pos": u.position, "kind": "start"})
	var active_target := u.attack_target if u.order == Entity.Order.ATTACK else u.target_id
	var active := _point(world, u.order, u.target_pos, active_target)
	if active.is_empty():
		return [] as Array[Dictionary]
	out.append(active)
	for q in u.queue:
		var p := _point(world, q.order, q.target_pos, q.target_id)
		if not p.is_empty():
			out.append(p)
	return out


## A building's rally route: the building (kind "start"), then each
## waypoint ("move", "attack", "gather", "follow"). Empty without a route.
static func rally_points(world: World, b: Entity) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if b == null or b.rally_queue.is_empty():
		return out
	out.append({"pos": b.position, "kind": "start"})
	for q in b.rally_queue:
		var kind := "attack" if q.order == Entity.Order.ATTACK_MOVE else "move"
		var pos := q.target_pos
		if q.order == Entity.Order.GATHER:
			kind = "gather"
		elif q.target_id >= 0:
			kind = "follow"
			var t := world.get_entity(q.target_id)
			if t != null:
				pos = t.position
		out.append({"pos": pos, "kind": kind, "target_id": q.target_id})
	return out


static func _point(world: World, order: int, target_pos: Vector2i, target_id: int) -> Dictionary:
	var kind: String = KIND_BY_ORDER.get(order, "")
	if kind.is_empty():
		return {}
	var pos := target_pos
	if target_id >= 0:
		var t := world.get_entity(target_id)
		if t == null:
			return {}
		pos = t.position
	return {"pos": pos, "kind": kind, "order": order, "target_id": target_id}
