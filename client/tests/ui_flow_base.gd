## Shared state, the check() recorder and scene helpers of the end-to-end
## controls test (ui_flow_test.gd, through ui_flow_steps.gd). Split from
## ui_flow_test.gd to keep each file under the line limit.
extends SceneTree

const Driver = preload("scenario_driver.gd")
const Entity = preload("res://sim/entity.gd")
const OrderPaths = preload("res://scripts/order_paths.gd")
const TestRunner = preload("res://sim/tests/test_runner.gd")

var d: Driver
var failures: Array[String] = []
var checks := 0
var _errors: TestRunner.ErrorCounter


func check(cond: bool, msg: String) -> void:
	checks += 1
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond:
		failures.append(msg)


func _hotkey_of(game: Node, action: String, arg: String) -> String:
	for b in game.hud.command_card.get_children():
		if b.action == action and b.arg == arg:
			return b.hotkey
	return ""


## An order ring is showing: red (attack) or green (move/gather).
func _has_marker(game: Node, red: bool) -> bool:
	for n in game.get_tree().get_nodes_in_group(&"order_markers"):
		if true:
			var c: Color = n.get_meta("color")
			if (red and c.r > 0.9 and c.g < 0.5) or (not red and c.g > 0.9 and c.r < 0.5):
				return true
	return false


## Nearest spot to `near` where `building` may be placed and that is on screen.
func _free_site(g: Node, building: String, near: Vector3) -> Vector3:
	var Placement = load("res://scripts/placement.gd")
	g.camera_rig.focus(near)
	for r in range(0, 20):
		for k in 12:
			var q := near + Vector3(cos(k * TAU / 12.0), 0, sin(k * TAU / 12.0)) * r
			if Placement.check(g.world, 0, building, q).is_empty() and not g.hud.is_over_hud(d.screen_of_ground(q)):
				return Placement.snap(q)
	return near


## An unfinished `type` within 1.5 units of `pos`, or null.
func _site_near(w, type: String, pos: Vector2i) -> Entity:
	for e in w.entities():
		if e.type_id == type and e.constructing and (e.position - pos).length() < 1500:
			return e
	return null


## Holds `key` (Input state, as a real key-down) while the camera runs for
## a second, then releases it; returns how far the camera moved.
func _held_key_moves(rig, key: Key) -> float:
	var start: Vector3 = rig.position
	rig._velocity = Vector2.ZERO
	for pressed: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = key
		e.physical_keycode = key
		e.pressed = pressed
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		if pressed:
			for i in 30:
				rig._process(1.0 / 30.0)
	var moved: float = rig.position.distance_to(start)
	rig.position = start
	rig._velocity = Vector2.ZERO
	return moved
