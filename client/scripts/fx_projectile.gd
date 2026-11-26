## A flying projectile visual: acid/fire/venom globs lob in a short arc,
## stingers fly flat and fast. Leaves a fading trail and splashes on arrival.
## Follows `target_fn` (homing) or flies to `fallback_target`.
extends Node3D

const Burst := preload("res://scripts/fx_burst.gd")

signal landed

const STYLES := {
	"acid": {"color": Color(0.65, 1.0, 0.2), "size": 0.09, "arc": 0.22, "glow": 3.0},
	"fire": {"color": Color(1.0, 0.5, 0.12), "size": 0.1, "arc": 0.2, "glow": 4.0},
	"venom": {"color": Color(0.7, 0.35, 1.0), "size": 0.085, "arc": 0.25, "glow": 2.5},
	"stinger": {"color": Color(0.95, 0.9, 0.75), "size": 0.03, "arc": 0.0, "glow": 1.0},
}
const TRAIL := 9

var style := "acid"
var speed := 16.0
var target_fn: Callable
var fallback_target := Vector3.ZERO

var _start := Vector3.ZERO
var _flat := Vector3.ZERO       ## position along the straight line (no arc)
var _total := 0.0
var _done := false
var _history: Array[Vector3] = []
var _body: MeshInstance3D
var _trail: MultiMeshInstance3D

static var _meshes: Dictionary = {}
static var _mats: Dictionary = {}


func _ready() -> void:
	var st: Dictionary = STYLES.get(style, STYLES.acid)
	_start = global_position
	_flat = _start
	_total = maxf(_start.distance_to(_target()), 0.1)
	_body = MeshInstance3D.new()
	_body.mesh = _mesh(style)
	_body.material_override = _material(style, st.color, st.glow, false)
	_body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_body)
	_trail = MultiMeshInstance3D.new()
	_trail.top_level = true
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trail.multimesh = MultiMesh.new()
	_trail.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_trail.multimesh.mesh = _mesh("trail")
	_trail.multimesh.instance_count = TRAIL
	_trail.material_override = _material("trail_" + style, st.color, st.glow * 0.6, true)
	add_child(_trail)
	_trail.global_transform = Transform3D.IDENTITY


func _target() -> Vector3:
	if target_fn.is_valid():
		var t: Variant = target_fn.call()
		if t != null:
			return t
	return fallback_target


func _process(delta: float) -> void:
	if _done:
		return
	var st: Dictionary = STYLES.get(style, STYLES.acid)
	var to := _target()
	var step := speed * delta
	var d := to - _flat
	if d.length() <= step:
		land(to, true)
		return
	var prev := global_position
	_flat += d.normalized() * step
	var remaining := _flat.distance_to(to)
	var prog := clampf(1.0 - remaining / maxf(_total, 0.1), 0.0, 1.0)
	global_position = _flat + Vector3(0, sin(prog * PI) * _total * float(st.arc), 0)
	var vel := global_position - prev
	if vel.length_squared() > 1e-8:
		# Globs stretch along the flight path; stingers point along it.
		var fwd := vel.normalized()
		var up := Vector3.UP if absf(fwd.y) < 0.98 else Vector3.RIGHT
		_body.global_basis = Basis.looking_at(fwd, up)
	_history.push_front(global_position)
	if _history.size() > TRAIL:
		_history.pop_back()
	_draw_trail(float(st.size))


func _draw_trail(size: float) -> void:
	for i in TRAIL:
		if i >= _history.size():
			_trail.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), global_position))
			continue
		var s := size * (1.0 - float(i) / TRAIL) * 0.8
		_trail.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * s), _history[i]))


## Arrival (also called by the sim's impact event): splash and disappear.
func land(at: Vector3, splash := true) -> void:
	if _done:
		return
	_done = true
	global_position = at
	var st: Dictionary = STYLES.get(style, STYLES.acid)
	if splash:
		var fx: Node3D = Burst.sparks(at, Vector3.UP, 0.6) if style == "stinger" else Burst.splash(at, st.color, 0.9)
		get_parent().add_child(fx)
	landed.emit()
	queue_free()


static func _mesh(kind: String) -> Mesh:
	if _meshes.has(kind):
		return _meshes[kind]
	var m: Mesh
	match kind:
		"stinger":
			# Thin dark lancet along -Z.
			var c := CylinderMesh.new()
			c.top_radius = 0.0
			c.bottom_radius = 0.025
			c.height = 0.38
			c.radial_segments = 6
			c.rings = 1
			var st := SurfaceTool.new()
			st.append_from(c, 0, Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO))
			m = st.commit()
		"trail":
			var s := SphereMesh.new()
			s.radius = 1.0
			s.height = 2.0
			s.radial_segments = 6
			s.rings = 3
			m = s
		_:
			# Glob: a teardrop of liquid, tail toward +Z (behind).
			var s := SphereMesh.new()
			s.radius = 1.0
			s.height = 2.0
			s.radial_segments = 10
			s.rings = 6
			var st := SurfaceTool.new()
			var size: float = STYLES.get(kind, STYLES.acid).size
			st.append_from(s, 0, Transform3D(Basis.from_scale(Vector3(size, size, size * 1.6)), Vector3.ZERO))
			m = st.commit()
	_meshes[kind] = m
	return m


static func _material(key: String, color: Color, glow: float, trail: bool) -> Material:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color, 0.45 if trail else 1.0)
	m.roughness = 0.05
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = glow
	if trail:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if key == "stinger":
		m.albedo_color = Color(0.12, 0.1, 0.08)
		m.emission = color * 0.3
		m.emission_energy_multiplier = 0.4
	_mats[key] = m
	return m
