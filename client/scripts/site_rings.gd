## Placement hint: while a colony anchor (the race's feeder) is being placed
## on a map with expansion sites, every site's colony ring pulses on the
## ground, since the sim only accepts the anchor inside one
## (sim/expansion_sites.gd). Child of the placement ghost, but top level so
## the rings stay on the sites.
extends Node3D

const ExpansionSites = preload("res://sim/expansion_sites.gd")
const Fixed = preload("res://sim/fixed.gd")
const EntityViews = preload("res://scripts/entity_views.gd")

const COLOR := Color(1.0, 0.86, 0.35, 0.5)

var _t := 0.0
var _mat := StandardMaterial3D.new()


func _ready() -> void:
	top_level = true
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.no_depth_test = true
	_mat.albedo_color = COLOR
	visible = false


func show_for(world, type_id: String) -> void:
	clear()
	var def = world.data.buildings.get(type_id)
	if world.expansion.sites.is_empty() or not ExpansionSites.is_anchor(def):
		return
	for s: Dictionary in world.expansion.sites:
		var p := Vector2(Fixed.to_float(s["pos"].x), Fixed.to_float(s["pos"].y))
		var r := Fixed.to_float(int(s["radius"]))
		var t := TorusMesh.new()
		t.inner_radius = maxf(r - 0.35, 0.1)
		t.outer_radius = r
		t.rings = 48
		t.ring_segments = 4
		var mi := MeshInstance3D.new()
		mi.mesh = t
		mi.material_override = _mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(p.x, EntityViews.ground_y(p.x, p.y) + 0.1, p.y)
		mi.scale = Vector3(1, 0.3, 1)
		add_child(mi)
	visible = true


func clear() -> void:
	for c in get_children():
		c.queue_free()
	visible = false


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	_mat.albedo_color.a = 0.35 + 0.25 * sin(_t * 4.0)
	var k := 1.0 + 0.04 * sin(_t * 4.0)
	for c in get_children():
		(c as Node3D).scale = Vector3(k, 0.3, k)
