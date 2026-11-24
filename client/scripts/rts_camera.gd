## StarCraft 2 style RTS camera: fixed steep pitch, no rotation, pan and zoom
## clamped to the map.
##
## Pan: arrow keys, screen edges, or middle-mouse drag. Letter keys are left
## free for commands (A attack, S stop, H hold, ...), as in SC2.
##
## The rig node sits on the ground at the look-at point; the Camera3D child
## sits behind and above it at `distance`. Pan velocity eases in and out so
## edge scrolling and keys feel smooth instead of snapping to full speed.
extends Node3D

@export var pitch_deg := 57.0
@export var fov := 42.0
@export var pan_speed := 30.0              ## World units/s at default distance.
@export var pan_acceleration := 9.0        ## Higher = snappier start/stop.
@export var edge_margin_px := 14
@export var edge_pan_enabled := true
@export var min_distance := 16.0
@export var max_distance := 46.0
@export var zoom_step := 3.5
@export var zoom_smoothing := 10.0
## Pan limits on the ground plane (x, z). Set by the game from the map size.
@export var bounds := Rect2(-60, -60, 120, 120)

## Optional terrain picking: (origin, dir) -> Vector3 hit or null. Without
## it the camera picks against the flat y = 0 plane.
var terrain_ray: Callable = Callable()
## Optional terrain height (x, z) -> float for the look-at point.
var height_at: Callable = Callable()

## Screen point (fraction of the viewport) that focus() puts the target
## under. The game raises it so focused things sit above the bottom HUD.
var focus_anchor := Vector2(0.5, 0.5)

var distance := 34.0
var _target_distance := 34.0
var _velocity := Vector2.ZERO
## Edge scrolling arms only once the cursor has been in the window's interior
## (away from the edges), and disarms when the pointer leaves or focus goes.
## A window opening under a cursor that rests near an edge gets "enter"
## motion events at the edge; without this the camera slid off the base.
var _mouse_seen := false
## Last pointer position from motion events (viewport coordinates).
var _mouse_pos := Vector2(-1, -1)
var _middle_drag := false

@onready var camera: Camera3D = $Camera3D


func _ready() -> void:
	camera.fov = fov
	_target_distance = distance
	_place_camera()


func _process(delta: float) -> void:
	# Pan speed scales with zoom so the screen moves at the same visual rate.
	var target_velocity := _pan_input() * pan_speed * (distance / 34.0)
	_velocity = _velocity.lerp(target_velocity, 1.0 - exp(-pan_acceleration * delta))
	if _velocity.length_squared() < 0.0001:
		_velocity = Vector2.ZERO
	position.x += _velocity.x * delta
	position.z += _velocity.y * delta
	_clamp_to_bounds()
	distance = lerpf(distance, _target_distance, 1.0 - exp(-zoom_smoothing * delta))
	_place_camera()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse_pos = event.position
		var size := get_viewport().get_visible_rect().size
		var inner := Rect2(Vector2.ZERO, size).grow(-edge_margin_px * 3.0)
		if inner.has_point(event.position):
			_mouse_seen = true
		if _middle_drag:
			_drag_pan(event.relative)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_MIDDLE and not event.pressed:
		_middle_drag = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_MOUSE_EXIT or what == NOTIFICATION_APPLICATION_FOCUS_OUT \
			or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_mouse_seen = false


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				_target_distance = clampf(_target_distance - zoom_step, min_distance, max_distance)
			MOUSE_BUTTON_WHEEL_DOWN:
				_target_distance = clampf(_target_distance + zoom_step, min_distance, max_distance)
			MOUSE_BUTTON_MIDDLE:
				_middle_drag = true


## Grab-the-ground pan: the point under the cursor follows the mouse.
func _drag_pan(relative: Vector2) -> void:
	var px := get_viewport().get_visible_rect().size.y
	# World units per pixel at the look-at distance for this fov.
	var per_px := 2.0 * distance * tan(deg_to_rad(fov) / 2.0) / px
	position.x -= relative.x * per_px
	position.z -= relative.y * per_px / sin(deg_to_rad(pitch_deg))
	_clamp_to_bounds()


## Puts `ground_point` under the focus anchor (screen centre by default).
func focus(ground_point: Vector3) -> void:
	position = Vector3(ground_point.x, position.y, ground_point.z)
	_velocity = Vector2.ZERO
	_clamp_to_bounds()
	if focus_anchor != Vector2(0.5, 0.5) and is_inside_tree():
		_place_camera()
		var vp := get_viewport().get_visible_rect().size
		var plane := Plane(Vector3.UP, position.y)
		var at: Variant = plane.intersects_ray(camera.project_ray_origin(vp * focus_anchor),
			camera.project_ray_normal(vp * focus_anchor))
		if at != null:
			position.x += ground_point.x - at.x
			position.z += ground_point.z - at.z
			_clamp_to_bounds()


## Ground-plane (y = 0) point under a screen position, or null if the ray
## points at the sky.
func screen_to_ground(screen_pos: Vector2) -> Variant:
	var origin := camera.project_ray_origin(screen_pos)
	var normal := camera.project_ray_normal(screen_pos)
	if terrain_ray.is_valid():
		var hit: Variant = terrain_ray.call(origin, normal)
		if hit != null:
			return hit
	return Plane(Vector3.UP, 0.0).intersects_ray(origin, normal)


func _pan_input() -> Vector2:
	var dir := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_UP):
		dir.y -= 1
	if Input.is_physical_key_pressed(KEY_DOWN):
		dir.y += 1
	if Input.is_physical_key_pressed(KEY_LEFT):
		dir.x -= 1
	if Input.is_physical_key_pressed(KEY_RIGHT):
		dir.x += 1
	if DisplayServer.window_is_focused():
		dir += edge_dir(get_viewport().get_visible_rect().size)
	return dir.limit_length(1.0)


## Screen-edge scroll direction for the last pointer position: zero until
## the pointer has been in the window's interior (see _mouse_seen), while
## middle-dragging, and while the pointer is outside the window (a cursor on
## a second monitor must not scroll forever).
func edge_dir(size: Vector2) -> Vector2:
	var dir := Vector2.ZERO
	if not edge_pan_enabled or not _mouse_seen or _middle_drag:
		return dir
	var mouse := _mouse_pos
	if not Rect2(Vector2.ZERO, size).has_point(mouse):
		return dir
	if mouse.x <= edge_margin_px:
		dir.x -= 1
	elif mouse.x >= size.x - edge_margin_px:
		dir.x += 1
	if mouse.y <= edge_margin_px:
		dir.y -= 1
	elif mouse.y >= size.y - edge_margin_px:
		dir.y += 1
	return dir


## The look-at point stays inside the map. The far (top) edge gets extra room
## because the angled view shows less ground above the look-at point.
func _clamp_to_bounds() -> void:
	position.x = clampf(position.x, bounds.position.x, bounds.end.x)
	position.z = clampf(position.z, bounds.position.y + 6.0, bounds.end.y)
	# Look at the ground under the rig so hills do not swallow the view.
	position.y = height_at.call(position.x, position.z) if height_at.is_valid() else 0.0


func _place_camera() -> void:
	var pitch := deg_to_rad(pitch_deg)
	camera.position = Vector3(0.0, sin(pitch) * distance, cos(pitch) * distance)
	camera.rotation = Vector3(-pitch, 0.0, 0.0)
