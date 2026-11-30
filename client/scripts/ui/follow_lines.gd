## Thin green line from each selected follower to the unit it follows, with
## a small chain badge on the leader. Reads the sim's FOLLOW order when it
## has one (Agent BC), else the client's own follow links
## (order_actions.gd `follows`). Drawn in 2D over the world, under the HUD.
extends Control

const Entity = preload("res://sim/entity.gd")
const EntityViews = preload("res://scripts/entity_views.gd")

const GREEN := Color(0.3, 1.0, 0.37, 0.75)
const GOLD := Color("ffd34a")

## The match (game.gd).
var g: Node
var _follow_order := -1


static func attach(game: Node) -> Control:
	var c := new()
	c.g = game
	var root: Control = game.hud.get_node("Root")
	root.add_child(c)
	root.move_child(c, 0)
	return c


func _ready() -> void:
	name = "FollowLines"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_follow_order = int(Entity.Order.get("FOLLOW", -1))


## Leader id for follower `e`, or -1.
func leader_of(e: Entity) -> int:
	if _follow_order >= 0:
		return e.target_id if e.order == _follow_order else -1
	return int(g.actions.extra.follows.get(e.id, -1))


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if g.world == null or g.camera_rig == null:
		return
	var cam: Camera3D = g.camera_rig.camera
	var leaders := {}
	for id in g.selection.ids:
		var e: Entity = g.world.get_entity(id)
		if e == null or not e.alive:
			continue
		var lid := leader_of(e)
		var l: Entity = g.world.get_entity(lid) if lid >= 0 else null
		if l == null or not l.alive:
			continue
		var a: Variant = _screen(cam, e)
		var b: Variant = _screen(cam, l)
		if a == null or b == null:
			continue
		draw_line(a, b, GREEN, 1.5, true)
		leaders[lid] = b
	for p: Vector2 in leaders.values():
		_chain(p + Vector2(10, -18))


func _screen(cam: Camera3D, e: Entity) -> Variant:
	var w := EntityViews.to_3d(e.position)
	w.y = EntityViews.ground_y(w.x, w.z) + 0.3
	if cam.is_position_behind(w):
		return null
	return cam.unproject_position(w)


## Two interlocked links: the "following" badge.
func _chain(at: Vector2) -> void:
	for i in 2:
		var c := at + Vector2(i * 7, i * 4)
		draw_arc(c, 5.0, 0, TAU, 14, Color(0, 0, 0, 0.8), 3.5, true)
		draw_arc(c, 5.0, 0, TAU, 14, GOLD if i == 0 else Color("dfe6ee"), 2.0, true)
