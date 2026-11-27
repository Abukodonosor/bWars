## Transformation effect between two models: mutations (a worker becoming a
## soldier) and hero evolutions (queen -> hybrid -> apex). The old form
## crumbles away (shader dissolve) while the new one swells out of it with a
## bright flash, so the upgrade reads at a glance.
##   TransformFx.play(old_node, new_node)   # both already in the tree
extends RefCounted

const FxParams := preload("res://scripts/models/fx_params.gd")
const FADE_TIME := 0.8
const GROW_TIME := 0.9


static func play(old_node: Node3D, new_node: Node3D) -> void:
	if old_node != null:
		fade_out(old_node)
	if new_node != null:
		grow_in(new_node)


## Dissolves `node` and frees it.
static func fade_out(node: Node3D, time := FADE_TIME) -> void:
	if not node.is_inside_tree():
		node.queue_free()
		return
	var tw := node.create_tween()
	tw.tween_method(func(t: float) -> void: _set_param(node, "dissolve", t), 0.0, 1.0, time)
	tw.tween_callback(node.queue_free)


## Grows `node` from 60% with a flash that fades as it reaches full size.
static func grow_in(node: Node3D, time := GROW_TIME) -> void:
	if not node.is_inside_tree():
		return
	var full := node.scale
	node.scale = full * 0.6
	var tw := node.create_tween().set_parallel(true)
	tw.tween_property(node, "scale", full, time).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(t: float) -> void: _set_param(node, "hit_flash", t), 1.0, 0.0, time)
	shine_burst(node)


## Evolution shine: a bright star flash at chest height and two expanding
## gold-white rings on the ground, so an evolving unit reads at RTS zoom.
static func shine_burst(node: Node3D, color := Color(1.0, 0.85, 0.45)) -> void:
	var host := node.get_parent().get_parent() if node.get_parent() != null else null
	if host == null:
		return
	var fx: GDScript = load("res://scripts/fx_burst.gd")
	var at := node.global_position
	var r := maxf(node.scale.x, 0.5) * 1.2
	host.add_child(fx.call("star", at + Vector3(0, 0.6 * r, 0), 0.9 * r))
	host.add_child(fx.call("shockwave", at, r, color))
	host.add_child(fx.call("shockwave", at, r * 1.8, Color.WHITE))


static func _set_param(node: Node, param: String, value: float) -> void:
	if not is_instance_valid(node):
		return
	for gi in node.find_children("*", "GeometryInstance3D", true, false):
		FxParams.set_param(gi as GeometryInstance3D, param, value)
