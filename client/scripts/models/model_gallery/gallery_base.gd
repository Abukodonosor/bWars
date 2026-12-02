## State, model display, info line, stage lights and argument parsing for
## model_gallery.gd.
extends Node3D

const Registry := preload("res://scripts/models/model_registry.gd")
const Mat := preload("res://scripts/models/chitin_materials.gd")
const ShadowBlob := preload("res://scripts/models/shadow_blob.gd")
## Default data flight_height; the client raises air models to it.
const FLIGHT_HEIGHT := 2.5
const TEAMS: Array[Color] = [Color("d8432b"), Color("7b4fd6"), Color("e0b02a"), Color("2fa5c9")]
## Species shown as extra entries for the ant roster.
const SPECIES_ENTRIES := ["ant_worker@red_ants", "ant_worker@yellow_ants", "ant_soldier@red_ants",
	"ant_soldier@yellow_ants"]
const TURN_SPEED := 0.35

var _entries: PackedStringArray = []
var _index := 0
var _team := 0
var _table: Node3D
var _model: Node3D
var _spin := true
var _walk := false
var _stage_i := 2
var _damage_i := 0
var _args := {}
var _frames_left := -1
var _sheet_dir := ""
var _list: ItemList
var _info: Label

@onready var camera: Camera3D = $Camera3D


# --- showing one model ---

func _show(i: int) -> void:
	_index = posmod(i, _entries.size())
	if _table != null:
		_table.queue_free()
		_table = null
	var entry := _entries[_index]
	var parts := entry.split("@")
	var id := parts[0]
	var species := parts[1] if parts.size() > 1 else ""
	var team := Color.WHITE if Registry.RESOURCES.has(id) else TEAMS[_team]
	_table = Node3D.new()
	_table.name = "Table"
	add_child(_table)
	_model = Registry.build(id, team, species)
	_table.add_child(_model)
	var big := Registry.BUILDINGS.has(id)
	var air := Registry.is_air(id)
	var radius := 2.6 if big else (1.3 if Registry.RESOURCES.has(id) else 1.2)
	_add_disc(radius)
	if air:
		_model.position.y = FLIGHT_HEIGHT
		_table.add_child(ShadowBlob.make(0.5))
	var rig := _rig()
	if rig != null and rig.get("auto_speed") != null:
		rig.set("auto_speed", false)
	_stage_i = 2
	_damage_i = 0
	_place_camera(id, big, air)
	_update_info()
	if _list != null:
		_list.select(_index)
		_list.ensure_current_is_visible()


func _place_camera(id: String, big: bool, air: bool) -> void:
	var s: float = _model.scale.x
	var dist := 4.5 if id.ends_with("_node") or Registry.RESOURCES.has(id) else (9.0 if big else 3.2 * maxf(s, 0.8))
	if id.ends_with("tower"):
		dist = 11.0
	_table.rotation.y = deg_to_rad(float(_args.get("angle", "-35" if big else "-55")))
	camera.position = Vector3(dist * 0.35, dist * 0.65, -dist)
	var look_y := 1.0 if big else 0.35 * maxf(s, 1.0)
	if air:
		camera.position += Vector3(0, 1.8, 0)
		look_y = FLIGHT_HEIGHT
	camera.look_at(Vector3(0, look_y, 0))


func _add_disc(radius: float) -> void:
	var disc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius * 1.04
	cyl.height = 0.08
	disc.mesh = cyl
	disc.position.y = -0.04
	disc.material_override = Mat.matte(Color(0.17, 0.16, 0.15), {"mottle_scale": 2.0, "rim": 0.0})
	_table.add_child(disc)


func _rig() -> Node:
	if _model == null:
		return null
	return _model if _model.has_method("strike") or _model.has_method("set_construction") else null



func _update_info() -> void:
	if _info == null:
		return
	var id := _entries[_index]
	var extra := ""
	if _rig() != null and _rig().has_method("set_construction"):
		extra = "   stage %s  damage %d%%" % [["scaffold", "growing", "done"][_stage_i], int([0, 40, 80][_damage_i])]
	_info.text = "%d/%d  %s%s\n←/→ browse  W walk  A/R attack  H hit  K die  C stage  D damage  T team" % [
		_index + 1, _entries.size(), id, extra]



func _setup_stage() -> void:
	$KeyLight.look_at_from_position(Vector3(-13, 12, -4), Vector3.ZERO)
	$FillLight.look_at_from_position(Vector3(10, 5, -8), Vector3.ZERO)
	$RimLight.look_at_from_position(Vector3(5, 6, 14), Vector3.ZERO)
	$Ground.position.y = -0.02
	$Ground.material_override = Mat.matte(Color(0.15, 0.15, 0.09),
			{"mottle_scale": 0.35, "mottling": 0.35, "rim": 0.0, "paint_gradient": 0.0})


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
