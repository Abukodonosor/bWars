## Model gallery: every model on a turntable under key/fill/rim lighting, to
## judge art quality. Units alternate between walking and idling so both
## procedural animations are visible.
##
## Run:   godot --path client res://scenes/model_gallery.tscn
## Keys:  Space = toggle turntables, W = force walk, I = force idle, wheel = zoom
## Screenshot mode (after `--`):
##   --shot <file.png>   save a PNG after the warm-up frames, then quit
##   --frames <n>        warm-up frames before the shot (default 90)
##   --only <id>         show one model close up (id or id@species)
##   --time <seconds>    advance animations by this much before the shot
## Headless runs (CI smoke) build everything and quit without rendering.
extends Node3D

const Registry := preload("res://scripts/models/model_registry.gd")
const Mat := preload("res://scripts/models/chitin_materials.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")
const ShadowBlob := preload("res://scripts/models/shadow_blob.gd")
## Default data flight_height. The client raises air models to this height
## and draws the ground blob, so the gallery does the same.
const FLIGHT_HEIGHT := 2.5

## [id, species, team colour, label]
const UNITS := [
	["ant_worker", "", Color(0.2, 0.45, 1.0), "Worker Ant"],
	["ant_worker", "red_ants", Color(0.2, 0.45, 1.0), "Red Worker"],
	["ant_worker", "yellow_ants", Color(0.55, 0.25, 0.85), "Yellow Worker"],
	["ant_soldier", "red_ants", Color(0.2, 0.45, 1.0), "Red Soldier"],
	["ant_soldier", "yellow_ants", Color(0.55, 0.25, 0.85), "Yellow Soldier"],
	["spider_spiderling", "", Color(0.1, 0.85, 0.55), "Spiderling"],
	["spider_trapdoor", "", Color(1.0, 0.35, 0.15), "Trapdoor Spider"],
	["bee_worker", "", Color(0.2, 0.45, 1.0), "Bee Worker"],
	["bee_fighter", "", Color(0.85, 0.15, 0.2), "Bee Fighter"],
]
const PROPS := [
	["ant_hive", "", Color(0.2, 0.45, 1.0), "Ant Hive"],
	["spider_nest", "", Color(0.1, 0.85, 0.55), "Spider Nest"],
	["food_node", "", Color.WHITE, "Food"],
	["minerals_node", "", Color.WHITE, "Minerals"],
]
const UNIT_SPACING := 2.2
const PROP_SPACING := 6.0
const TURN_SPEED := 0.35

var _tables: Array[Node3D] = []
var _rigs: Array[Node3D] = []
var _spin := true
var _walk_mode := "cycle"   # cycle | walk | idle
var _time := 0.0
var _args := {}
var _frames_left := -1

@onready var camera: Camera3D = $Camera3D


func _ready() -> void:
	_args = _parse_args(OS.get_cmdline_user_args())
	_setup_stage()
	var only: String = _args.get("only", "")
	if only != "":
		_build_single(only)
	else:
		_build_all()
	if DisplayServer.get_name() == "headless":
		print("[gallery] built %d models headless, quitting" % _tables.size())
		get_tree().quit.call_deferred(0)
		return
	if _args.has("shot"):
		_frames_left = int(_args.get("frames", "90"))
		var t := float(_args.get("time", "0"))
		if t > 0.0:
			_advance(t)


func _process(delta: float) -> void:
	_advance(delta)
	if _frames_left > 0:
		_frames_left -= 1
		if _frames_left == 0:
			_save_shot(_args["shot"])


func _advance(delta: float) -> void:
	_time += delta
	if _spin:
		for t in _tables:
			t.rotate_y(TURN_SPEED * delta)
	# Walk 4 s, idle 4 s, so both procedural animations get shown.
	var walking := _walk_mode == "walk" or (_walk_mode == "cycle" and fmod(_time, 8.0) < 4.0)
	for r in _rigs:
		r.set("move_speed", 1.2 * r.scale.x if walking else 0.0)
		if delta > 0.05:
			# Fast-forward (screenshot --time): step the rig in small slices.
			var left := delta
			while left > 0.0:
				r.call("_pose", minf(left, 1.0 / 60.0))
				left -= 1.0 / 60.0


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_SPACE: _spin = not _spin
			KEY_W: _walk_mode = "walk" if _walk_mode != "walk" else "cycle"
			KEY_I: _walk_mode = "idle" if _walk_mode != "idle" else "cycle"
	elif event is InputEventMouseButton and event.pressed:
		var dir := camera.global_basis.z
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			camera.global_position -= dir * 1.0
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			camera.global_position += dir * 1.0


## Classic three-point rig, aimed from code so the intent stays readable:
## warm key from front-left casting soft shadows, cool fill from the right,
## strong rim from behind to separate dark chitin from the ground.
func _setup_stage() -> void:
	$KeyLight.look_at_from_position(Vector3(-13, 12, -4), Vector3.ZERO)
	$FillLight.look_at_from_position(Vector3(10, 5, -8), Vector3.ZERO)
	$RimLight.look_at_from_position(Vector3(5, 6, 14), Vector3.ZERO)
	$Ground.position.y = -0.02   # below the turntable tops: no z-fighting
	$Ground.material_override = Mat.matte(Color(0.15, 0.15, 0.09),
			{"mottle_scale": 0.35, "mottling": 0.35, "rim": 0.0, "paint_gradient": 0.0})


## The camera looks along +Z (models face -Z, toward it), so screen-left is
## world +X: lay rows out from +X to read left to right.
func _build_all() -> void:
	var x0 := (UNITS.size() - 1) * UNIT_SPACING * 0.5
	for i in UNITS.size():
		_add_table(UNITS[i], Vector3(x0 - i * UNIT_SPACING, 0, -2.5), 0.95)
	x0 = (PROPS.size() - 1) * PROP_SPACING * 0.5
	for i in PROPS.size():
		_add_table(PROPS[i], Vector3(x0 - i * PROP_SPACING, 0, 4.5), 2.6)
	camera.position = Vector3(0, 9.0, -16.5)
	camera.look_at(Vector3(0, 0.4, 1.4))


func _build_single(spec: String) -> void:
	var parts := spec.split("@")
	var entry: Array = [parts[0], parts[1] if parts.size() > 1 else "", Color(0.2, 0.45, 1.0), parts[0]]
	_add_table(entry, Vector3.ZERO, 2.6 if parts[0].contains("hive") or parts[0].contains("nest") else 1.2)
	var big := parts[0].contains("hive") or parts[0].contains("nest") or parts[0].ends_with("_node")
	var dist := 4.5 if parts[0].ends_with("_node") else (8.5 if big else 3.2)
	# Fixed 3/4 front view for comparable shots; --angle turns the model.
	_spin = false
	_tables[0].rotation.y = deg_to_rad(float(_args.get("angle", "-35" if big else "-55")))
	camera.position = Vector3(dist * 0.35, dist * 0.65, -dist)
	var air := Registry.is_air(parts[0])
	if air:
		camera.position += Vector3(0, 1.8, 0)
	camera.look_at(Vector3(0, 1.0 if big else (FLIGHT_HEIGHT if air else 0.35), 0))


func _add_table(entry: Array, pos: Vector3, radius: float) -> void:
	var table := Node3D.new()
	table.position = pos
	add_child(table)
	var disc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius * 1.04
	cyl.height = 0.08
	disc.mesh = cyl
	disc.position.y = -0.04
	disc.material_override = Mat.matte(Color(0.17, 0.16, 0.15), {"mottle_scale": 2.0, "rim": 0.0})
	table.add_child(disc)
	var model := Registry.build(entry[0], entry[2], entry[1])
	table.add_child(model)
	if Registry.is_air(entry[0]):
		model.position.y = FLIGHT_HEIGHT
		table.add_child(ShadowBlob.make(0.5))
	if model.get("move_speed") != null:
		model.set("auto_speed", false)   # on a turntable, "movement" is the spin
		_rigs.append(model)
	_tables.append(table)
	var label := Label3D.new()
	label.text = entry[3]
	label.font_size = 32
	label.pixel_size = 0.006
	label.outline_size = 10
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = pos + Vector3(0, 0.05, -radius - 0.35)
	add_child(label)


func _save_shot(path: String) -> void:
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var err := img.save_png(path)
	print("[gallery] saved %s (%s)" % [path, error_string(err)])
	get_tree().quit(0 if err == OK else 1)


static func _parse_args(args: PackedStringArray) -> Dictionary:
	var out := {}
	var i := 0
	while i < args.size():
		var a := args[i]
		if a.begins_with("--"):
			var k := a.substr(2)
			if k.contains("="):
				out[k.get_slice("=", 0)] = k.get_slice("=", 1)
			elif i + 1 < args.size() and not args[i + 1].begins_with("--"):
				out[k] = args[i + 1]
				i += 1
			else:
				out[k] = "1"
		i += 1
	return out
