## The game's RTS camera, with editor manners: no edge panning (the docks sit
## at the edges), no WASD while typing in a field, middle-drag to pan, and
## ground picking against the real heightfield instead of y = 0.
extends "res://scripts/rts_camera.gd"

## Set by the owner: Callable(origin: Vector3, dir: Vector3) -> Variant (Vector3 or null).
var ground_ray: Callable
var keyboard_enabled := true


func _init() -> void:
	edge_pan_enabled = false
	min_distance = 8.0
	max_distance = 150.0
	distance = 70.0
	pan_speed = 34.0


func _ready() -> void:
	super()
	_target_distance = distance


func _pan_input() -> Vector2:
	if not keyboard_enabled:
		return Vector2.ZERO
	var focus := get_tree().root.gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit or focus is SpinBox:
		return Vector2.ZERO
	return super()


## The editor has no letter hotkeys for units, so WASD pans here as well as
## the arrows (the game camera leaves letters to command hotkeys).
func key_dir() -> Vector2:
	var dir := super()
	dir.y += (1.0 if Input.is_physical_key_pressed(KEY_S) else 0.0) - (1.0 if Input.is_physical_key_pressed(KEY_W) else 0.0)
	dir.x += (1.0 if Input.is_physical_key_pressed(KEY_D) else 0.0) - (1.0 if Input.is_physical_key_pressed(KEY_A) else 0.0)
	return dir


func zoom_by(steps: float) -> void:
	_target_distance = clampf(_target_distance + zoom_step * steps, min_distance, max_distance)


func set_distance(d: float) -> void:
	_target_distance = clampf(d, min_distance, max_distance)
	distance = _target_distance
	_place_camera()


func screen_to_ground(screen_pos: Vector2) -> Variant:
	var origin := camera.project_ray_origin(screen_pos)
	var normal := camera.project_ray_normal(screen_pos)
	if ground_ray.is_valid():
		var hit: Variant = ground_ray.call(origin, normal)
		if hit != null:
			return hit
	return super(screen_pos)


## Pans so the ground under `from` ends up under `to` (screen pixels).
func drag_pan(from: Vector2, to: Vector2) -> void:
	var a: Variant = super.screen_to_ground(from)
	var b: Variant = super.screen_to_ground(to)
	if a != null and b != null:
		position += Vector3(a.x - b.x, 0.0, a.z - b.z)
		position.x = clampf(position.x, bounds.position.x, bounds.end.x)
		position.z = clampf(position.z, bounds.position.y, bounds.end.y)
