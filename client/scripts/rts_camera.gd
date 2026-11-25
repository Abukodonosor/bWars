## StarCraft 2 style RTS camera: fixed steep pitch, no rotation, pan and zoom
## clamped to the map.
##
## Pan: arrow keys, WASD (only while `letter_keys_pan`; the game turns it off
## when units are selected, because A/S are attack/stop then), screen-edge
## scrolling, or middle-mouse drag.
##
## Edge scrolling, as in WC3/SC2: with the window focused, a cursor within
## `edge_margin_px` of a window edge pans that way (corners diagonally),
## faster the closer it is to the edge, scaled by zoom and `edge_speed`. It
## reads the real cursor every frame, so it works right after launch or an
## alt-tab without a first mouse move. The game confines the mouse to the
## window during a match, so windowed and fullscreen behave the same; if the
## pointer is outside an unconfined window, scrolling stops, except while a
## selection box is being dragged past the edge.
##
## The rig node sits on the ground at the look-at point; the Camera3D child
## sits behind and above it at `distance`. Pan velocity eases in and out so
## edge scrolling and keys feel smooth instead of snapping to full speed.
extends Node3D

@export var pitch_deg := 57.0
@export var fov := 42.0
@export var pan_speed := 30.0              ## World units/s at default distance.
@export var pan_acceleration := 9.0        ## Higher = snappier start/stop.
@export var edge_margin_px := 16
@export var edge_pan_enabled := true
## Edge scroll speed multiplier (player setting).
@export var edge_speed := 1.0
## Fraction of full speed at the inner border of the edge zone; full speed
## right at the window edge.
@export var edge_ramp_min := 0.5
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
var _middle_drag := false

## WASD pans (the game clears it while letters are unit commands).
var letter_keys_pan := true
## Set by the game while a selection box is dragged: keeps scrolling when
## the pointer leaves the window past an edge.
var selection_dragging := false
## Where the pointer is, in viewport coordinates. Overridable for tests.
var pointer_source: Callable = func() -> Vector2: return get_viewport().get_mouse_position()
## Whether the window has focus. Overridable for tests. Headless runs have no
## pointer at all (it reads as 0,0: a corner), so they never edge-scroll.
var focus_source: Callable = func() -> bool:
	return DisplayServer.window_is_focused() and DisplayServer.get_name() != "headless"
## False after the pointer leaves the window (until it re-enters). Starts
## true: the match is opened by clicking Start in this same window, or a
## confined mouse is inside by definition.
var pointer_inside := true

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
		# Motion only arrives while the pointer is over the window.
		pointer_inside = true
		if _middle_drag:
			_drag_pan(event.relative)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_MIDDLE and not event.pressed:
		_middle_drag = false


func _notification(what: int) -> void:
	# The root window forwards these to every node.
	if what == NOTIFICATION_WM_MOUSE_EXIT:
		pointer_inside = false
	elif what == NOTIFICATION_WM_MOUSE_ENTER:
		pointer_inside = true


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


## Keys plus edge scroll, as a velocity factor (1 = pan_speed).
func _pan_input() -> Vector2:
	var dir := Vector2.ZERO
	var up := Input.is_physical_key_pressed(KEY_UP) or letter_keys_pan and Input.is_physical_key_pressed(KEY_W)
	var down := Input.is_physical_key_pressed(KEY_DOWN) or letter_keys_pan and Input.is_physical_key_pressed(KEY_S)
	var left := Input.is_physical_key_pressed(KEY_LEFT) or letter_keys_pan and Input.is_physical_key_pressed(KEY_A)
	var right := Input.is_physical_key_pressed(KEY_RIGHT) or letter_keys_pan and Input.is_physical_key_pressed(KEY_D)
	dir.y += (1.0 if down else 0.0) - (1.0 if up else 0.0)
	dir.x += (1.0 if right else 0.0) - (1.0 if left else 0.0)
	dir = dir.limit_length(1.0)
	var edge := edge_dir(get_viewport().get_visible_rect().size) * edge_speed
	return (dir + edge).limit_length(maxf(1.0, edge_speed))


## Edge scroll vector for the current pointer, or zero when edge scrolling
## is off, the window is unfocused, the camera is being middle-dragged, or
## the pointer has left the window (unless a selection box is being dragged:
## then the pointer is treated as sitting on the nearest edge).
func edge_dir(size: Vector2) -> Vector2:
	if not edge_pan_enabled or _middle_drag or not focus_source.call():
		return Vector2.ZERO
	var p: Vector2 = pointer_source.call()
	var outside := not Rect2(Vector2.ZERO, size).has_point(p)
	if outside or not pointer_inside:
		if not selection_dragging:
			return Vector2.ZERO
		p = p.clamp(Vector2.ZERO, size - Vector2.ONE)
	return edge_vector(p, size, edge_margin_px, edge_ramp_min)


## Pure edge-zone maths (tested headless). Per axis: 0 outside the zone,
## else a signed strength from `ramp_min` at the zone's inner border to 1
## at the window edge. Corners give both axes (diagonal). Points outside
## the rect count as on the edge.
static func edge_vector(p: Vector2, size: Vector2, margin: float, ramp_min := 0.5) -> Vector2:
	if margin <= 0.0 or size.x <= margin * 2.0 or size.y <= margin * 2.0:
		return Vector2.ZERO
	return Vector2(_edge_axis(p.x, size.x, margin, ramp_min), _edge_axis(p.y, size.y, margin, ramp_min))


static func _edge_axis(v: float, length: float, margin: float, ramp_min: float) -> float:
	# Distance into the zone, 0 at its inner border .. margin at the edge
	# pixel (the last pixel is length - 1).
	var low := margin - v
	var high := v - (length - 1.0 - margin)
	if low > 0.0:
		return -lerpf(ramp_min, 1.0, clampf(low / margin, 0.0, 1.0))
	if high > 0.0:
		return lerpf(ramp_min, 1.0, clampf(high / margin, 0.0, 1.0))
	return 0.0


## Applies the player's settings (see settings.gd).
func apply_settings(s: RefCounted) -> void:
	edge_pan_enabled = s.edge_scroll
	edge_speed = s.edge_speed
	edge_margin_px = s.edge_margin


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
