## Angled top-down RTS camera (WC3 style).
##
## The rig node sits on the ground at the look-at point; the Camera3D child
## orbits it at `distance`. Panning moves the rig, zoom changes the distance and
## flattens the pitch a little when close, so close-ups show more horizon.
extends Node3D

@export var pan_speed := 28.0              ## World units/s at reference distance.
@export var edge_margin_px := 12
@export var edge_pan_enabled := true
@export var min_distance := 10.0
@export var max_distance := 60.0
@export var zoom_step := 4.0
@export var zoom_smoothing := 10.0
@export var pitch_near_deg := 45.0         ## Pitch at min_distance.
@export var pitch_far_deg := 60.0          ## Pitch at max_distance.
@export var fov := 50.0
## Pan limits on the ground plane (x, z). Set by the game from the map size.
@export var bounds := Rect2(-80, -80, 160, 160)

var distance := 32.0
var _target_distance := 32.0

@onready var camera: Camera3D = $Camera3D


func _ready() -> void:
	camera.fov = fov
	_target_distance = distance
	_place_camera()


func _process(delta: float) -> void:
	var dir := _pan_input()
	if dir != Vector2.ZERO:
		# Scale with zoom so panning feels the same on screen at every height.
		var speed := pan_speed * (distance / 32.0)
		position.x += dir.x * speed * delta
		position.z += dir.y * speed * delta
	position.x = clampf(position.x, bounds.position.x, bounds.end.x)
	position.z = clampf(position.z, bounds.position.y, bounds.end.y)
	distance = lerpf(distance, _target_distance, 1.0 - exp(-zoom_smoothing * delta))
	_place_camera()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				_target_distance = clampf(_target_distance - zoom_step, min_distance, max_distance)
			MOUSE_BUTTON_WHEEL_DOWN:
				_target_distance = clampf(_target_distance + zoom_step, min_distance, max_distance)


func focus(ground_point: Vector3) -> void:
	position = Vector3(ground_point.x, 0.0, ground_point.z)


## Ground-plane (y = 0) point under a screen position, or null if the ray
## points at the sky.
func screen_to_ground(screen_pos: Vector2) -> Variant:
	var origin := camera.project_ray_origin(screen_pos)
	var normal := camera.project_ray_normal(screen_pos)
	return Plane(Vector3.UP, 0.0).intersects_ray(origin, normal)


func _pan_input() -> Vector2:
	var dir := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		dir.y -= 1
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		dir.y += 1
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		dir.x -= 1
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		dir.x += 1
	if edge_pan_enabled and DisplayServer.window_is_focused():
		var vp := get_viewport()
		var mouse := vp.get_mouse_position()
		var size := vp.get_visible_rect().size
		# Only while the cursor is inside the window, or a cursor resting on a
		# second monitor would scroll forever.
		if Rect2(Vector2.ZERO, size).has_point(mouse):
			if mouse.x <= edge_margin_px:
				dir.x -= 1
			elif mouse.x >= size.x - edge_margin_px:
				dir.x += 1
			if mouse.y <= edge_margin_px:
				dir.y -= 1
			elif mouse.y >= size.y - edge_margin_px:
				dir.y += 1
	return dir.limit_length(1.0)


func _place_camera() -> void:
	var t := inverse_lerp(min_distance, max_distance, distance)
	var pitch := deg_to_rad(lerpf(pitch_near_deg, pitch_far_deg, clampf(t, 0.0, 1.0)))
	camera.position = Vector3(0.0, sin(pitch) * distance, cos(pitch) * distance)
	camera.look_at(global_position, Vector3.UP)
