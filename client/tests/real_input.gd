## Real-input driver for windowed tests: every click, drag and key goes
## through Input.parse_input_event at *window* coordinates, i.e. the same
## path as the OS mouse: window -> stretch transform -> GUI (HUD controls,
## mouse filters) -> _input -> _unhandled_input -> camera ray picking.
## Screen targets are computed from world positions with the game's camera,
## then mapped through the root viewport's stretch transform, so the tests
## also cover a window that is not 1600x900.
## Under --headless there is no window to deliver parsed events, so the same
## events go through root.push_input (viewport pipeline: GUI -> _input ->
## _unhandled_input) instead. Run headless unless you are at the machine:
## a visible window grabs the desktop's mouse and keyboard.
extends RefCounted

const Entity = preload("res://sim/entity.gd")
const Fixed = preload("res://sim/fixed.gd")
const Placement = preload("res://scripts/placement.gd")

## Device id stamped on injected events, so stray real-desktop events can be
## told apart (see foreign_events).
const INJECTED_DEVICE := 77
## Real (non-injected) mouse/key events seen during the run, for diagnosis.
var foreign_events: Array[String] = []

var tree: SceneTree
var game: Node
var shot_dir := "/tmp/bugwars"
var _mouse := Vector2.ZERO
var _buttons := 0


func _init(scene_tree: SceneTree) -> void:
	tree = scene_tree
	DirAccess.make_dir_recursive_absolute(shot_dir)
	tree.root.window_input.connect(func(ev: InputEvent) -> void:
		if (ev is InputEventMouse or ev is InputEventKey) and ev.device != INJECTED_DEVICE:
			if foreign_events.size() < 20:
				foreign_events.append("%d: %s" % [Engine.get_process_frames(), ev.as_text()]))


## After an order: commands apply on the next sim tick (50 ms), so wait a
## little over one tick of game time before checking the sim.
func settle() -> void:
	await frames(2)
	await wait(0.08)


func frames(n: int) -> void:
	for i in n:
		await tree.process_frame


## Waits `seconds` of game time (Engine.time_scale speeds long waits up).
func wait(seconds: float) -> void:
	await tree.create_timer(seconds, true, false, false).timeout


## Polls until cond() or `seconds` of game time pass. Returns cond().
func wait_until(cond: Callable, seconds: float) -> bool:
	var t := 0.0
	while t < seconds:
		if cond.call():
			return true
		await tree.process_frame
		t += tree.root.get_process_delta_time() if tree.root.get_process_delta_time() > 0 else 0.016
	return cond.call()


# --- Coordinates ---

## Steps the sim itself (game._step_sim, the game's own step) until cond()
## or `seconds` of GAME time (20 ticks each) have run. Waiting on sim
## outcomes by wall clock was flaky: the client caps sim work per frame, so
## a loaded machine ran too few ticks inside the timeout. A frame is yielded
## every half second of game time so views and the HUD keep up.
func sim_until(cond: Callable, seconds: float) -> bool:
	var ticks := int(seconds * Fixed.TICK_RATE)
	for i in ticks:
		if cond.call():
			return true
		game._step_sim()
		if i % (Fixed.TICK_RATE / 2) == 0:
			await tree.process_frame
	return cond.call()


## Viewport (game/GUI) coordinates -> window pixels, as the OS reports them.
func to_window(p: Vector2) -> Vector2:
	# push_input (headless) takes viewport coordinates directly.
	return p if headless else tree.root.get_final_transform() * p


func world_to_screen(p: Vector3) -> Vector2:
	return game.camera_rig.camera.unproject_position(p)


func pos3(id: int) -> Vector3:
	var v: Variant = game.views.interpolated_position(id)
	if v != null:
		return v
	var e: Entity = game.world.get_entity(id)
	return Vector3(Fixed.to_float(e.position.x), 0, Fixed.to_float(e.position.y))


func screen_of(id: int) -> Vector2:
	return world_to_screen(pos3(id))


## Ground point at (x, z) with the terrain height, on screen.
func screen_of_ground(x: float, z: float) -> Vector2:
	var y: float = game.EntityViews.ground_y(x, z)
	return world_to_screen(Vector3(x, y, z))


## True if a screen point is on the visible 3D view (not under the HUD).
func on_open_ground(p: Vector2) -> bool:
	var vp := tree.root.get_visible_rect()
	return vp.grow(-20).has_point(p) and not game.hud.is_over_hud(p)


# --- Events ---

var headless := DisplayServer.get_name() == "headless"


func _send(e: InputEvent) -> void:
	if headless:
		# Without an OS pointer the GUI only hovers/clicks where the mouse is.
		if e is InputEventMouse:
			tree.root.warp_mouse(e.position)
		tree.root.push_input(e, true)
	else:
		Input.parse_input_event(e)


func move_mouse(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	var w := to_window(p)
	e.position = w
	e.global_position = w
	e.relative = w - _mouse
	e.button_mask = _buttons
	_mouse = w
	e.device = INJECTED_DEVICE
	_send(e)


func _button(p: Vector2, button: MouseButton, pressed: bool, shift := false, ctrl := false, double := false) -> void:
	var e := InputEventMouseButton.new()
	var w := to_window(p)
	e.position = w
	e.global_position = w
	e.button_index = button
	e.pressed = pressed
	e.double_click = double
	e.shift_pressed = shift
	e.ctrl_pressed = ctrl
	var bit := 1 << (button - 1)
	_buttons = (_buttons | bit) if pressed else (_buttons & ~bit)
	e.button_mask = _buttons
	e.device = INJECTED_DEVICE
	_send(e)


func click(p: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT, shift := false, ctrl := false) -> void:
	move_mouse(p)
	await frames(2)
	_button(p, button, true, shift, ctrl)
	await frames(2)
	_button(p, button, false, shift, ctrl)
	await settle()


## Clicks an entity where it is drawn *this frame* (units walk while the
## pointer travels), at `offset` px from its foot.
func click_entity(id: int, button: MouseButton = MOUSE_BUTTON_LEFT, offset := Vector2.ZERO, shift := false) -> void:
	move_mouse(screen_of(id) + offset)
	await frames(2)
	var p := screen_of(id) + offset
	move_mouse(p)
	_button(p, button, true, shift)
	_button(p, button, false, shift)
	await settle()


func right_click(p: Vector2, shift := false) -> void:
	await click(p, MOUSE_BUTTON_RIGHT, shift)


func drag(from: Vector2, to: Vector2, shift := false) -> void:
	move_mouse(from)
	await frames(2)
	_button(from, MOUSE_BUTTON_LEFT, true, shift)
	await frames(2)
	for i in range(1, 9):
		move_mouse(from.lerp(to, i / 8.0))
		await frames(1)
	_button(to, MOUSE_BUTTON_LEFT, false, shift)
	await frames(3)


## Box-selects the given entities with a real drag around their screen spots.
func box_select(ids: Array[int], margin := 28.0) -> void:
	var r := Rect2(screen_of(ids[0]), Vector2.ZERO)
	for id in ids:
		r = r.expand(screen_of(id))
	r = r.grow(margin)
	await drag(r.position, r.end)


func key(code: Key, shift := false, ctrl := false) -> void:
	for pressed: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.unicode = code if code >= KEY_A and code <= KEY_Z and pressed else 0
		e.pressed = pressed
		e.shift_pressed = shift
		e.ctrl_pressed = ctrl
		e.device = INJECTED_DEVICE
		_send(e)
		await frames(2)
	await settle()


## Centre of the command card slot with this action (and arg), or null.
func card_slot(action: String, arg: String = "") -> Variant:
	for b in game.hud.command_card.get_children():
		if b.visible and b.action == action and (arg.is_empty() or b.arg == arg):
			return b.get_global_rect().get_center()
	return null


func card_hotkey(action: String, arg: String = "") -> String:
	for b in game.hud.command_card.get_children():
		if b.action == action and (arg.is_empty() or b.arg == arg):
			return b.hotkey
	return ""


## Saves the frame to shot_dir (windowed runs only; headless renders nothing).
func screenshot(name: String) -> String:
	if headless:
		return ""
	await RenderingServer.frame_post_draw
	var path := shot_dir.path_join(name + ".png")
	tree.root.get_texture().get_image().save_png(path)
	print("  shot  ", path)
	return path


# --- World queries ---

func ids_of(owner: int, type_id: String) -> Array[int]:
	var out: Array[int] = []
	for e in game.world.entities():
		if e.owner == owner and e.type_id == type_id and not e.hidden:
			out.append(e.id)
	return out


func first_of(owner: int, kind: Entity.Kind, type_id := "") -> Entity:
	for e in game.world.entities():
		if e.owner == owner and e.kind == kind and (type_id.is_empty() or e.type_id == type_id):
			return e
	return null


func nearest_of(owner: int, kind: Entity.Kind, from: Vector3, type_id := "") -> Entity:
	var best: Entity = null
	var best_d := INF
	for e in game.world.entities():
		if e.owner == owner and e.kind == kind and (type_id.is_empty() or e.type_id == type_id):
			var d := pos3(e.id).distance_to(from)
			if d < best_d:
				best = e
				best_d = d
	return best


## Order markers (expanding rings) currently shown, as their colours.
func marker_colors() -> Array[Color]:
	var out: Array[Color] = []
	for c in tree.get_nodes_in_group(&"order_markers"):
		if true:
			out.append(c.get_meta("color"))
	return out


# --- Camera and spots ---

## Centres the camera on `p` with a real left-click on the minimap.
func look_at(p: Vector3) -> void:
	var mm: Control = game.hud.minimap
	await click(mm.get_global_rect().position + mm.to_map(p))
	await frames(5)


func minimap_point(p: Vector3) -> Vector2:
	var mm: Control = game.hud.minimap
	return mm.get_global_rect().position + mm.to_map(p)


## Nearest open, on-screen ground point to `p` (a small spiral search).
func open_ground_near(p: Vector3) -> Vector3:
	for r in range(0, 12):
		for k in 8:
			var q := p + Vector3(cos(k * PI / 4.0), 0, sin(k * PI / 4.0)) * r
			if game.world.placement_error("ant_house", Placement.to_fixed(Placement.snap(q))).is_empty() \
					and on_open_ground(screen_of_ground(q.x, q.z)):
				return q
	return p


## Nearest on-screen spot where `building` may be placed right now.
func buildable_near(p: Vector3, building: String) -> Vector3:
	for r in range(0, 16):
		for k in 8:
			var q := p + Vector3(cos(k * PI / 4.0), 0, sin(k * PI / 4.0)) * r
			if Placement.check(game.world, 0, building, q).is_empty() and on_open_ground(screen_of_ground(q.x, q.z)):
				return q
	return p


## Selects a single own unit with a real click; returns the selected id or -1.
func select_one(id: int) -> int:
	await click_entity(id)
	return game.selection.ids[0] if game.selection.ids.size() == 1 else -1
