## Which entity is under a screen point. Units win over buildings, buildings
## over resource nodes. Buildings are hit by their collision footprint
## (half_extents, projected on the ground under the cursor) OR by their model
## silhouette on screen, with a generous minimum so small buildings are easy
## to click. Fogged things have no view position and are skipped.
extends RefCounted

const Entity = preload("res://sim/entity.gd")
const Fixed = preload("res://sim/fixed.gd")

## Extra screen pixels around every silhouette.
const SLACK_PX := 6.0
## Smallest screen half-width a unit / building counts as.
const MIN_UNIT_PX := 12.0
const MIN_BUILDING_PX := 30.0
## World units of slack around a building's footprint.
const FOOTPRINT_SLACK := 0.4
## Class ranks: lower wins whenever anything of that class is hit.
const RANK := {Entity.Kind.UNIT: 0, Entity.Kind.BUILDING: 1, Entity.Kind.RESOURCE: 2}

var world
var views: Node3D
var camera_rig: Node3D


func _init(w, v: Node3D, rig: Node3D) -> void:
	world = w
	views = v
	camera_rig = rig


## `skip`: ids never returned (right-click skips the selected units so the
## building they crowd around still takes the order).
func at(screen_pos: Vector2, view_rect: Rect2, skip: Array[int] = []) -> Entity:
	var cam: Camera3D = camera_rig.camera
	var ground: Variant = camera_rig.screen_to_ground(screen_pos)
	# Far off-screen points project to meaningless coordinates near the
	# camera plane; only consider what is (nearly) in view.
	var view := view_rect.grow(200.0)
	var best: Entity = null
	var best_score := INF
	for e: Entity in world.entities():
		if e.hidden or skip.has(e.id):
			continue
		var pos: Variant = views.interpolated_position(e.id)
		if pos == null or cam.is_position_behind(pos) or not view.has_point(cam.unproject_position(pos)):
			continue
		var s := _score(e, pos, screen_pos, ground, cam)
		if s < 0.0:
			continue
		s += float(RANK.get(e.kind, 2)) * 10.0
		if s < best_score:
			best = e
			best_score = s
	return best


## 0..~2 when hit (lower = more centred), -1 when missed.
func _score(e: Entity, pos: Vector3, screen_pos: Vector2, ground: Variant, cam: Camera3D) -> float:
	var building := e.kind == Entity.Kind.BUILDING
	if building and ground != null:
		var f := _footprint_score(e, pos, ground)
		if f >= 0.0:
			return f
	var r: float = Fixed.to_float(e.radius)
	var top: Variant = views.bar_anchor(e.id)
	var h: float = clampf((top.y - pos.y) * 0.85 if top != null else r, 0.2, 12.0)
	var base_px := cam.unproject_position(pos)
	var top_px := cam.unproject_position(pos + Vector3(0, h, 0))
	var r_px := base_px.distance_to(cam.unproject_position(pos + cam.global_basis.x * r))
	var reach := maxf(r_px, MIN_BUILDING_PX if building else MIN_UNIT_PX) + SLACK_PX
	var d := screen_pos.distance_to(Geometry2D.get_closest_point_to_segment(screen_pos, base_px, top_px))
	if d > reach:
		return -1.0
	# Silhouette hits on a building rank after footprint hits on it.
	return d / reach + (1.0 if building else 0.0)


## Ground point inside the (slack-grown) rectangle footprint: 0 at the
## centre, 1 at the edge; -1 outside.
func _footprint_score(e: Entity, pos: Vector3, ground: Vector3) -> float:
	var he := Vector2(Fixed.to_float(e.half_extents.x), Fixed.to_float(e.half_extents.y))
	if he == Vector2.ZERO:
		var r := Fixed.to_float(e.radius)
		he = Vector2(r, r)
	he += Vector2(FOOTPRINT_SLACK, FOOTPRINT_SLACK)
	var d := Vector2(absf(ground.x - pos.x) / he.x, absf(ground.z - pos.z) / he.y)
	var n := maxf(d.x, d.y)
	return n if n <= 1.0 else -1.0
