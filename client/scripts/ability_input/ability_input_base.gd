## State, floating text, eggs and ring/disc meshes for ability_input.gd.
extends Node3D

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Command = preload("res://sim/command.gd")
const GameData = preload("res://sim/game_data.gd")
const Fixed = preload("res://sim/fixed.gd")
const EntityViews = preload("res://scripts/entity_views.gd")
const AbilityOrders = preload("res://scripts/ability_orders.gd")

const RANGE_COLOR := Color(0.45, 1.0, 0.5, 0.75)
const AOE_COLOR := Color(1.0, 0.75, 0.25, 0.28)
const AOE_EDGE := Color(1.0, 0.8, 0.3, 0.9)
const OUT_OF_RANGE := Color(1.0, 0.35, 0.3, 0.9)

var world: World
var views: Node3D
var local_player := 0
## Hotkeys cast at the cursor without a confirming click (WC3 "quick cast").
var smart_cast := false
## (screen_pos) -> Entity or null, and (screen_pos) -> Vector3 or null; from game.gd.
var pick_entity: Callable
var pick_ground: Callable

## Armed ability ("" = not targeting) and the selection it was armed for.
var ability := ""
var caster_ids: Array[int] = []

var _range_ring: MeshInstance3D
var _aoe_disc: MeshInstance3D
var _aoe_ring: MeshInstance3D
var _eggs: Array[MeshInstance3D] = []
var _egg_mat: StandardMaterial3D


func _float_at(id: int, text: String, color: Color, size: int, seconds := 1.3, lift := 0.0) -> void:
	var e := world.get_entity(id)
	if e == null or e.hidden:
		return
	var pos: Variant = views.interpolated_position(id)
	var p: Vector3 = pos if pos != null else EntityViews.to_3d(e.position)
	var label := Label3D.new()
	label.text = text
	label.font_size = size
	label.outline_size = 8
	label.modulate = color
	label.outline_modulate = Color(0, 0, 0, 0.85)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.fixed_size = false
	label.pixel_size = 0.01
	label.position = p + Vector3(0, 2.2 + lift, 0)
	add_child(label)
	var tw := create_tween().set_parallel()
	tw.tween_property(label, "position:y", label.position.y + 1.6, seconds).set_ease(Tween.EASE_OUT)
	tw.tween_property(label, "modulate:a", 0.0, seconds).set_delay(seconds * 0.5)
	tw.chain().tween_callback(label.queue_free)


## Expanding ring where an area spell landed.
func _burst(at: Vector2i, radius: float) -> void:
	var ring := _ring_mesh(AOE_EDGE, 0.12)
	var p := EntityViews.to_3d(at)
	_place_ring(ring, p, radius * 0.3)
	var mat := ring.material_override as StandardMaterial3D
	var tw := create_tween().set_parallel()
	tw.tween_property(ring, "scale", Vector3(radius, 1, radius), 0.35).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.5)
	tw.chain().tween_callback(ring.queue_free)


func _sync_eggs() -> void:
	if world == null:
		return
	var eggs: Array[Dictionary] = world.abilities.eggs
	while _eggs.size() < eggs.size():
		var m := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.22
		s.height = 0.55
		m.mesh = s
		m.material_override = _egg_mat
		add_child(m)
		_eggs.append(m)
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 120.0)
	for i in _eggs.size():
		var m := _eggs[i]
		m.visible = i < eggs.size()
		if not m.visible:
			continue
		var egg: Dictionary = eggs[i]
		var p := EntityViews.to_3d(egg["pos"])
		var is_ready := 1.0 - float(egg["ticks"]) / maxi(int(egg["total"]), 1)
		m.position = p + Vector3(0, 0.25 + is_ready * 0.05 * pulse, 0)
		m.rotation.z = sin(Time.get_ticks_msec() / 90.0 + i) * 0.25 * is_ready
	_egg_mat.emission_energy_multiplier = 0.4 * pulse


func _ring_mesh(color: Color, thickness: float) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 1.0 - thickness
	t.outer_radius = 1.0
	t.rings = 48
	m.mesh = t
	m.material_override = _flat_mat(color)
	m.visible = false
	add_child(m)
	return m


func _place_ring(m: MeshInstance3D, at: Vector3, radius: float) -> void:
	m.visible = true
	m.position = Vector3(at.x, EntityViews.ground_y(at.x, at.z) + 0.06, at.z)
	m.scale = Vector3(radius, 0.05, radius)


static func _flat_mat(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	return mat
