## State, waits and coordinate mapping of the real-input driver (real_input.gd
## extends this). Split from real_input.gd to keep each file under the line
## limit.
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
var headless := DisplayServer.get_name() == "headless"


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
