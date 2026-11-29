## Ring indicator under encircled units (docs/SURROUND.md): a thin chain of
## red links around the unit with a small lock on its front edge. Pooled;
## reads entity.encircled each frame. Added by target_rings.gd.
extends Node3D

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Fixed = preload("res://sim/fixed.gd")
const EntityViews = preload("entity_views.gd")

const POOL := 16
const LINKS := 14
const COLOR := Color("ff3b30")

var world: World
var views: Node3D
var _pool: Array[Node3D] = []
var _mat: StandardMaterial3D


func _ready() -> void:
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color(COLOR, 0.85)
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.no_depth_test = true
	var link := TorusMesh.new()
	link.inner_radius = 0.05
	link.outer_radius = 0.09
	var body := BoxMesh.new()
	body.size = Vector3(0.22, 0.05, 0.18)
	var shackle := TorusMesh.new()
	shackle.inner_radius = 0.05
	shackle.outer_radius = 0.08
	for i in POOL:
		var root := Node3D.new()
		root.visible = false
		for k in LINKS:
			var a := TAU * k / LINKS
			var m := _mesh(link, Vector3(cos(a), 0.0, sin(a)))
			# Alternate links stand up: reads as a chain.
			m.rotation = Vector3(PI / 2 if k % 2 == 1 else 0.0, -a, 0.0)
			root.add_child(m)
		var lock := _mesh(body, Vector3(0.0, 0.05, 1.0))
		lock.name = "Lock"
		root.add_child(lock)
		var top := _mesh(shackle, Vector3(0.0, 0.05, 0.9))
		root.add_child(top)
		add_child(root)
		_pool.append(root)


func _mesh(mesh: Mesh, at: Vector3) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = _mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.position = at
	return m


func _process(_delta: float) -> void:
	if world == null:
		return
	var used := 0
	for e in world.entities():
		if used >= _pool.size():
			break
		if not e.is_unit() or not e.encircled or not e.alive:
			continue
		var p: Variant = views.interpolated_position(e.id) if views != null else null
		var at: Vector3 = p if p != null else EntityViews.to_3d(e.position)
		var r := maxf(Fixed.to_float(e.radius) * 1.25, 0.45)
		var n := _pool[used]
		n.position = Vector3(at.x, EntityViews.ground_y(at.x, at.z) + 0.06, at.z)
		n.scale = Vector3(r, 1.0, r)
		n.visible = true
		used += 1
	for i in range(used, _pool.size()):
		_pool[i].visible = false
