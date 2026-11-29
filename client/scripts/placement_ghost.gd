## Translucent building preview under the cursor while placing: green when
## the site is valid, red when not, with a footprint ring.
extends Node3D

const ModelFactory = preload("res://scripts/model_factory.gd")
const Fixed = preload("res://sim/fixed.gd")
const SiteRings = preload("res://scripts/site_rings.gd")

const OK_COLOR := Color(0.3, 1.0, 0.4, 0.45)
const BAD_COLOR := Color(1.0, 0.25, 0.2, 0.45)
## Alpha while the cursor is over the HUD (the ghost waits, faded, at the
## ground under the cursor until it moves out over the world).
const DIM_ALPHA := 0.15

var building_type := ""
var valid := false
var dimmed := false
var _model: Node3D
var _ring: MeshInstance3D
var _mat := StandardMaterial3D.new()
## Pulsing expansion-site rings while a colony anchor is placed.
var sites := SiteRings.new()


func _ready() -> void:
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Draw over everything: a red ghost overlapping a building would
	# otherwise vanish inside that building's mesh.
	_mat.no_depth_test = true
	_mat.render_priority = 10
	visible = false
	add_child(sites)


func show_for(type_id: String, radius: float) -> void:
	building_type = type_id
	if _model != null:
		_model.queue_free()
	if _ring != null:
		_ring.queue_free()
	_model = ModelFactory.create(type_id, ModelFactory.Category.BUILDING, Color.WHITE, radius)
	_apply_material(_model)
	add_child(_model)
	_ring = MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = radius
	disc.bottom_radius = radius
	disc.height = 0.03
	_ring.mesh = disc
	_ring.material_override = _mat
	_ring.position.y = 0.03
	add_child(_ring)
	visible = true


func hide_ghost() -> void:
	building_type = ""
	sites.clear()
	visible = false


func update(at: Vector3, is_valid: bool, dim := false) -> void:
	position = at
	valid = is_valid
	dimmed = dim
	var c := OK_COLOR if is_valid else BAD_COLOR
	if dim:
		c.a = DIM_ALPHA
	_mat.albedo_color = c


func _apply_material(n: Node) -> void:
	if n is GeometryInstance3D:
		(n as GeometryInstance3D).material_override = _mat
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in n.get_children():
		_apply_material(c)
