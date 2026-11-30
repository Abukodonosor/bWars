## Particle state, simulation, splats and cached meshes/materials for
## fx_burst.gd. The constructors stay in fx_burst.gd: their new() must build
## that script.
extends MultiMeshInstance3D

const SPLAT := preload("res://assets/shaders/splat.gdshader")
const EntityViews := preload("res://scripts/entity_views.gd")
const RenderSettings := preload("res://scripts/render_settings.gd")

var _pos := PackedVector3Array()
var _vel := PackedVector3Array()
var _life := PackedFloat32Array()
var _size := PackedFloat32Array()
var _max_life := 0.5
var _gravity := 9.0
var _drag := 1.5
var _stretch := 0.0
var _star := 0.0
var _trail := PackedVector3Array()
var _grow := 0.0
var _t := 0.0

static var _sphere: SphereMesh
static var _shard: BoxMesh
static var _mats: Dictionary = {}
static var _splat_mat: ShaderMaterial
static var _splat_mesh: QuadMesh


func _setup(at: Vector3, n: int, mat: Material, mesh: Mesh, life: float, gravity: float, drag: float) -> void:
	name = "Burst"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	top_level = true
	position = at
	_max_life = life
	_gravity = gravity
	_drag = drag
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = n
	material_override = mat
	_pos.resize(n)
	_vel.resize(n)
	_life.resize(n)
	_size.resize(n)
	_pos.fill(Vector3.ZERO)


## Ground splats live on their own (not in the burst) and are capped: in a
## big fight hundreds of hits would otherwise pile up fading decals.
const MAX_SPLATS := 48
static var _splats: Array[MeshInstance3D] = []


func _add_splat(at: Vector3, color: Color, radius: float) -> void:
	if _splat_mat == null:
		_splat_mat = ShaderMaterial.new()
		_splat_mat.shader = SPLAT
		_splat_mesh = QuadMesh.new()
		_splat_mesh.orientation = PlaneMesh.FACE_Y
		_splat_mesh.size = Vector2.ONE
	# Drop splats that already faded (in place: filter() would return an
	# untyped Array, which a typed array refuses).
	for i in range(_splats.size() - 1, -1, -1):
		if not is_instance_valid(_splats[i]):
			_splats.remove_at(i)
	if _splats.size() >= MAX_SPLATS:
		_splats.pop_front().queue_free()
	var s := MeshInstance3D.new()
	s.name = "Splat"
	s.mesh = _splat_mesh
	# Own material per splat (few, short-lived): no instance uniforms, which
	# the GLES3 Compatibility renderer rejects.
	var sm := _splat_mat.duplicate() as ShaderMaterial
	s.material_override = sm
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sm.set_shader_parameter("splat_color", color.darkened(0.2))
	sm.set_shader_parameter("seed", randf() * 10.0)
	sm.set_shader_parameter("fade", 1.0)
	_splats.append(s)
	# Parent to the burst's parent once we are in the tree, so the splat
	# outlives the burst.
	tree_entered.connect(func() -> void:
		get_parent().add_child.call_deferred(s)
		s.ready.connect(func() -> void:
			s.global_position = Vector3(at.x, EntityViews.ground_y(at.x, at.z) + 0.02, at.z)
			s.rotation.y = randf() * TAU
			s.scale = Vector3.ONE * radius * 2.0
			var tw := s.create_tween()
			tw.tween_interval(2.5)
			tw.tween_method(func(f: float) -> void: sm.set_shader_parameter("fade", f), 1.0, 0.0, 1.5)
			tw.tween_callback(s.queue_free)), CONNECT_ONE_SHOT)


func _process(delta: float) -> void:
	_t += delta
	if _star > 0.0 or not _trail.is_empty():
		_process_shape(delta)
		return
	var alive := false
	var g := Vector3(0, -_gravity, 0)
	var damp := 1.0 / (1.0 + _drag * delta)
	for i in _pos.size():
		if _life[i] <= 0.0:
			continue
		_life[i] -= delta
		if _life[i] <= 0.0:
			multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), _pos[i]))
			continue
		alive = true
		_vel[i] = (_vel[i] + g * delta) * damp
		_pos[i] += _vel[i] * delta
		var s := _size[i] * clampf(_life[i] / 0.15, 0.0, 1.0) + _grow * _t
		var basis := Basis.from_scale(Vector3.ONE * s)
		if _stretch > 0.0 and _vel[i].length_squared() > 0.01:
			# Sparks stretch along their velocity: motion-blur streaks.
			var v := _vel[i]
			var fwd := v.normalized()
			var side := fwd.cross(Vector3.UP if absf(fwd.y) < 0.95 else Vector3.RIGHT).normalized()
			basis = Basis(side * s, fwd.cross(side) * s, fwd * (s + v.length() * _stretch))
		multimesh.set_instance_transform(i, Transform3D(basis, _pos[i]))
	if not alive:
		queue_free()


## Stars and trails: fixed shapes that only fade (no physics).
func _process_shape(delta: float) -> void:
	var alive := false
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	for i in _life.size():
		_life[i] -= delta
		if _life[i] <= 0.0:
			multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), position))
			continue
		alive = true
		if _star > 0.0:
			# Two crossed bars facing the camera, swelling then shrinking.
			var k := sin(clampf(1.0 - _life[i] / 0.15, 0.0, 1.0) * PI)
			var face := cam.global_basis if cam != null else Basis.IDENTITY
			var bar := face * Basis(Vector3.BACK, PI * 0.25 + i * PI * 0.5)
			multimesh.set_instance_transform(i, Transform3D(bar * Basis.from_scale(Vector3(_star * 1.4, 0.05, 0.05) * k), Vector3.ZERO))
		else:
			var a: Vector3 = _trail[i] - position
			var b: Vector3 = _trail[i + 1] - position
			var mid := (a + b) * 0.5
			var dir := b - a
			if dir.length() < 1e-4:
				continue
			var fwd := dir.normalized()
			var side := fwd.cross(Vector3.UP if absf(fwd.y) < 0.95 else Vector3.RIGHT).normalized()
			var w := _size[i] * clampf(_life[i] / 0.2, 0.0, 1.0)
			multimesh.set_instance_transform(i, Transform3D(Basis(side * w, fwd.cross(side) * w * 3.0, dir * 0.5), mid))
	if not alive:
		queue_free()


static func _shape(kind: String) -> Mesh:
	if kind == "sphere":
		if _sphere == null:
			_sphere = SphereMesh.new()
			_sphere.radius = 1.0
			_sphere.height = 2.0
			_sphere.radial_segments = 8
			_sphere.rings = 4
		return _sphere
	if _shard == null:
		_shard = BoxMesh.new()
		_shard.size = Vector3(1.5, 1.5, 2.0)
	return _shard


static func _material(key: String, color: Color, emission: float) -> Material:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.12
	m.metallic_specular = 0.9
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	if key == "spark":
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if key == "smoke":
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.roughness = 1.0
		m.metallic_specular = 0.0
	_mats[key] = m
	return m
