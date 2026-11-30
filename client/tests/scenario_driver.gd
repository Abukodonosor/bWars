## Drives the real main scene with synthetic input, for the UI-flow test and
## the screenshot tour. Events go through Viewport.push_input, i.e. the same
## GUI -> _input -> _unhandled_input path a player's mouse takes, so a broken
## mouse_filter or a HUD panel swallowing clicks shows up here. (push_input
## rather than Input.parse_input_event because headless runs have no window
## to dispatch parsed events through.)
extends RefCounted

const Entity = preload("res://sim/entity.gd")
const EntityViews = preload("res://scripts/entity_views.gd")

var tree: SceneTree
var game: Node3D


func _init(scene_tree: SceneTree) -> void:
	tree = scene_tree


## `args` are launch flags (see game.gd); empty means the built-in demo base,
## which scripted checks use because its layout never changes.
func start(args: PackedStringArray = []) -> void:
	var game_script: GDScript = load("res://scripts/game.gd")
	game_script.force_demo = args.is_empty()
	game_script.test_args = args
	game = load("res://scenes/main.tscn").instantiate()
	tree.root.add_child(game)
	# Scripted runs have no real cursor (headless starts it at 0,0, a screen
	# corner), so edge scrolling would drift the camera between steps.
	game.camera_rig.edge_pan_enabled = false
	# The match builds in steps behind the loader (game_build.gd); wait for it.
	if not game.game_build.done:
		await game.game_build.finished
	game.camera_rig.focus(game.camera_rig.position)
	await frames(5)


## Ends a scripted run without the exit-time heap corruption (exit 134) the
## map-mode tests hit: the match (terrain meshes, tweens, the lambda the map
## installs in EntityViews.height_at) is freed while the engine still runs,
## and the test's GDScript logger is unregistered, because the engine keeps
## logging (leak reports) after the script language has shut down.
## Use as: `await d.shutdown(logger)` and then `quit(code)`.
func shutdown(logger: Logger = null) -> void:
	if logger != null:
		OS.remove_logger(logger)
	for n: Node in [game, tree.current_scene]:
		if n != null and is_instance_valid(n):
			n.queue_free()
	await frames(2)


func frames(n: int) -> void:
	for i in n:
		await tree.process_frame


## Advances the sim by `ticks` immediately (no waiting on wall-clock), using
## the game's own step so events (mutation slot swaps, messages) are handled.
func sim_ticks(ticks: int) -> void:
	for i in ticks:
		game._step_sim()
	await frames(2)


func world():
	return game.world


func screen_of(id: int) -> Vector2:
	var e: Entity = game.world.get_entity(id)
	return game.camera_rig.camera.unproject_position(EntityViews.to_3d(e.position))


func screen_of_ground(p: Vector3) -> Vector2:
	return game.camera_rig.camera.unproject_position(p)


func ids_of(owner: int, type_id: String) -> Array[int]:
	var out: Array[int] = []
	for e in game.world.entities():
		if e.owner == owner and e.type_id == type_id:
			out.append(e.id)
	return out


func entities(ids: Array[int]) -> Array[Entity]:
	var out: Array[Entity] = []
	for id in ids:
		var e: Entity = game.world.get_entity(id)
		if e != null:
			out.append(e)
	return out


func first_of_kind(owner: int, kind: Entity.Kind, type_id: String = "") -> Entity:
	for e in game.world.entities():
		if e.owner == owner and e.kind == kind and (type_id.is_empty() or e.type_id == type_id):
			return e
	return null


func click(pos: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT, shift := false, ctrl := false, double := false) -> void:
	_button(pos, button, true, shift, ctrl, double)
	await frames(1)
	_button(pos, button, false, shift, ctrl, false)
	await frames(2)


func drag(from: Vector2, to: Vector2, shift := false) -> void:
	_motion(from)
	_button(from, MOUSE_BUTTON_LEFT, true, shift, false, false)
	await frames(1)
	for i in range(1, 6):
		_motion(from.lerp(to, i / 5.0))
		await frames(1)
	_button(to, MOUSE_BUTTON_LEFT, false, shift, false, false)
	await frames(2)


func key(code: Key, ctrl := false, shift := false) -> void:
	for pressed: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = pressed
		e.ctrl_pressed = ctrl
		e.shift_pressed = shift
		tree.root.push_input(e, true)
		await frames(1)
	await frames(1)


## Centre of the command card slot with this action (and arg), or null.
func card_slot(action: String, arg: String = "") -> Variant:
	for b in game.hud.command_card.get_children():
		if b.action == action and (arg.is_empty() or b.arg == arg):
			return b.get_global_rect().get_center()
	return null


func screenshot(path: String) -> void:
	await frames(3)
	await RenderingServer.frame_post_draw
	var img := tree.root.get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	img.save_png(path)
	print("saved ", path)


func _button(pos: Vector2, button: MouseButton, pressed: bool, shift: bool, ctrl: bool, double: bool) -> void:
	_motion(pos)
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = pressed
	e.position = pos
	e.global_position = pos
	e.shift_pressed = shift
	e.ctrl_pressed = ctrl
	e.double_click = double
	if pressed:
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT
	tree.root.push_input(e, true)


func _motion(pos: Vector2) -> void:
	var m := InputEventMouseMotion.new()
	m.position = pos
	m.global_position = pos
	tree.root.warp_mouse(pos)
	tree.root.push_input(m, true)
