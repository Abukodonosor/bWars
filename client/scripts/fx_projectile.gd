## A flying projectile body, pooled (combat_fx.gd reuses landed ones).
## Styles:
##   acid / fire / venom  glowing globs lobbed in a short arc
##   stinger              dark lancet, flat and fast
##   barb                 slim spine/arrow oriented along its flight, whoosh
##                        streak, sticks in what it hits and fades
##   acid_shell / silk_ball / boulder  siege shells: a high parabola
##                        (ballistics.gd) over the sim's exact flight time,
##                        drip or smoke trail, a ground shadow that shrinks as
##                        it lands, a warning ring at the impact point for the
##                        last second
## Emits `landed(at, style)`; the big impact effects live in combat_fx.gd.
extends Node3D

const Burst := preload("res://scripts/fx_burst.gd")
const Ballistics := preload("res://scripts/ballistics.gd")

signal landed(at: Vector3, style: String)

const STYLES := {
	"acid": {"color": Color(0.65, 1.0, 0.2), "size": 0.09, "glow": 3.0},
	"fire": {"color": Color(1.0, 0.5, 0.12), "size": 0.1, "glow": 4.0},
	"venom": {"color": Color(0.7, 0.35, 1.0), "size": 0.085, "glow": 2.5},
	"stinger": {"color": Color(0.95, 0.9, 0.75), "size": 0.03, "glow": 1.0},
	"barb": {"color": Color(0.85, 0.95, 0.9), "size": 0.03, "glow": 0.6},
	"acid_shell": {"color": Color(0.6, 1.0, 0.25), "size": 0.24, "glow": 3.5},
	"silk_ball": {"color": Color(0.31, 0.89, 0.82), "size": 0.26, "glow": 2.2},
	"boulder": {"color": Color(0.5, 0.45, 0.4), "size": 0.26, "glow": 0.0},
}
const SIEGE := ["acid_shell", "silk_ball", "boulder"]
const TRAIL := 10
const WARN_TIME := 1.0

var style := "acid"
var speed := 16.0
var homing := false
var target_fn: Callable
var fallback_target := Vector3.ZERO
var splash := 1.5
var active := false

var _start := Vector3.ZERO
var _aim := Vector3.ZERO
var _h := 0.0
var _flight := 1.0
var _t := 0.0
var _drip := 0.0
var _history: Array[Vector3] = []
var _body: MeshInstance3D
var _trail: MultiMeshInstance3D
var _shadow: MeshInstance3D
var _ring: MeshInstance3D

static var _meshes: Dictionary = {}
static var _mats: Dictionary = {}


## (Re)starts this projectile: pooled nodes call this instead of new().
func launch(at: Vector3, aim: Vector3, p_style: String, p_speed: float, p_homing: bool, target: Callable,
		arc_height := -1.0, p_splash := 1.5) -> void:
	style = p_style if STYLES.has(p_style) else "acid"
	speed = maxf(p_speed, 0.5)
	homing = p_homing
	target_fn = target
	fallback_target = aim
	splash = p_splash
	_start = at
	_aim = aim
	var dist := Vector2(aim.x - at.x, aim.z - at.z).length()
	_h = arc_height if arc_height >= 0.0 else Ballistics.arc_height("", 0.0, dist, style)
	_flight = maxf(Ballistics.flight_time(at, aim, speed), 0.05)
	_t = 0.0
	_drip = 0.0
	_history.clear()
	active = true
	visible = true
	set_process(true)
	_ensure_nodes()
	var st: Dictionary = STYLES[style]
	_body.mesh = _mesh(style)
	_body.material_override = _material(style, st.color, st.glow, false)
	_body.visible = true
	_trail.material_override = _material("trail_" + style, st.color, maxf(st.glow, 0.6) * 0.6, true)
	var siege := style in SIEGE
	_shadow.visible = siege
	_ring.visible = false
	global_position = at


func _ensure_nodes() -> void:
	if _body != null:
		return
	_body = MeshInstance3D.new()
	_body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_body)
	_trail = MultiMeshInstance3D.new()
	_trail.top_level = true
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trail.multimesh = MultiMesh.new()
	_trail.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_trail.multimesh.mesh = _mesh("trail")
	_trail.multimesh.instance_count = TRAIL
	add_child(_trail)
	_shadow = MeshInstance3D.new()
	_shadow.top_level = true
	_shadow.mesh = _mesh("shadow")
	_shadow.material_override = _material("shadow", Color(0, 0, 0, 0.45), 0.0, true)
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shadow)
	_ring = MeshInstance3D.new()
	_ring.top_level = true
	_ring.mesh = _mesh("ring")
	_ring.material_override = _material("warn_ring", Color(1.0, 0.35, 0.15, 0.8), 2.5, true)
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)


func _target() -> Vector3:
	if homing and target_fn.is_valid():
		var t: Variant = target_fn.call()
		if t != null:
			return t
	return fallback_target


func _process(delta: float) -> void:
	if not active:
		return
	_t += delta
	var k := clampf(_t / _flight, 0.0, 1.0)
	if homing:
		_aim = _target()
	var pos := Ballistics.arc_point(_start, _aim, _h, k)
	global_position = pos
	var tangent := Ballistics.arc_tangent(_start, _aim, _h, k)
	if tangent.length_squared() > 1e-8:
		var fwd := tangent.normalized()
		_body.global_basis = Basis.looking_at(fwd, Vector3.UP if absf(fwd.y) < 0.98 else Vector3.RIGHT)
	_history.push_front(pos)
	if _history.size() > TRAIL:
		_history.pop_back()
	_draw_trail()
	if style in SIEGE:
		_siege_tick(delta, k, pos)
	if k >= 1.0:
		land(_aim, true)


## Shadow on the ground under the shell (shrinking as it comes down), a
## warning ring at the impact point for the last second, and a trail of
## acid drips or smoke puffs.
func _siege_tick(delta: float, k: float, pos: Vector3) -> void:
	var ground := _start.lerp(_aim, k)
	_shadow.global_position = Vector3(pos.x, ground.y + 0.03, pos.z)
	var s := lerpf(1.4, 0.45, k) * float(STYLES[style].size) * 4.0
	_shadow.scale = Vector3(s, 1.0, s)
	var left := (1.0 - k) * _flight
	_ring.visible = left <= WARN_TIME
	if _ring.visible:
		var pulse := 1.0 + 0.08 * sin(_t * 18.0)
		var r := lerpf(splash * 1.3, splash, 1.0 - left / WARN_TIME) * pulse
		_ring.global_position = _aim + Vector3(0, 0.05, 0)
		_ring.scale = Vector3(r, 1.0, r)
	_drip -= delta
	if _drip <= 0.0:
		_drip = 0.07
		var fx: Node3D = Burst.work("resin" if style == "acid_shell" else ("silk" if style == "silk_ball" else "dust"), pos)
		if fx != null:
			get_parent().add_child(fx)


func _draw_trail() -> void:
	var size: float = STYLES[style].size
	var streak := style == "barb" or style == "stinger"
	for i in TRAIL:
		if i >= _history.size() or (streak and i >= 6):
			_trail.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), global_position))
			continue
		var f := 1.0 - float(i) / TRAIL
		var s := size * f * (0.5 if streak else 0.8)
		_trail.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * s), _history[i]))


## Arrival (also called by the sim's impact event). Siege shells and globs
## leave the big effects to combat_fx via `landed`; barbs stick and fade.
func land(at: Vector3, splash_fx := true) -> void:
	if not active:
		return
	global_position = at
	if splash_fx:
		if style == "barb":
			_stick(at)
		elif style == "stinger":
			get_parent().add_child(Burst.sparks(at, Vector3.UP, 0.6))
		elif not style in SIEGE:
			get_parent().add_child(Burst.splash(at, STYLES[style].color, 0.9))
	landed.emit(at, style)
	deactivate()


## Back to the pool: hidden and idle until the next launch().
func deactivate() -> void:
	active = false
	visible = false
	set_process(false)
	if _ring != null:
		_ring.visible = false
	if _shadow != null:
		_shadow.visible = false


## A barb left stuck in the ground or the target, fading out over 2 s.
func _stick(at: Vector3) -> void:
	var barb := MeshInstance3D.new()
	barb.mesh = _mesh("barb")
	barb.material_override = _material("barb_stuck", Color(0.7, 0.75, 0.7), 0.2, false)
	barb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child(barb)
	barb.global_transform = Transform3D(_body.global_basis, at)
	var tw := barb.create_tween()
	tw.tween_interval(1.4)
	tw.tween_property(barb, "scale", Vector3.ONE * 0.01, 0.6)
	tw.tween_callback(barb.queue_free)


static func _mesh(kind: String) -> Mesh:
	if _meshes.has(kind):
		return _meshes[kind]
	var m: Mesh
	match kind:
		"stinger", "barb":
			# Slim lancet along -Z; barbs longer, with fletching-like vanes.
			var c := CylinderMesh.new()
			c.top_radius = 0.0
			c.bottom_radius = 0.025 if kind == "stinger" else 0.02
			c.height = 0.38 if kind == "stinger" else 0.55
			c.radial_segments = 6
			c.rings = 1
			var st := SurfaceTool.new()
			st.append_from(c, 0, Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO))
			if kind == "barb":
				var vane := BoxMesh.new()
				vane.size = Vector3(0.09, 0.005, 0.1)
				st.append_from(vane, 0, Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.22)))
				st.append_from(vane, 0, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(0, 0, 0.22)))
			m = st.commit()
		"trail":
			var s := SphereMesh.new()
			s.radius = 1.0
			s.height = 2.0
			s.radial_segments = 6
			s.rings = 3
			m = s
		"shadow":
			var q := CylinderMesh.new()
			q.top_radius = 0.5
			q.bottom_radius = 0.5
			q.height = 0.01
			q.radial_segments = 16
			m = q
		"ring":
			var t := TorusMesh.new()
			t.inner_radius = 0.92
			t.outer_radius = 1.0
			t.rings = 32
			m = t
		_:
			var s := SphereMesh.new()
			s.radius = 1.0
			s.height = 2.0
			s.radial_segments = 12
			s.rings = 8
			var st := SurfaceTool.new()
			var size: float = STYLES.get(kind, STYLES.acid).size
			var stretch := 1.6 if not kind in SIEGE else 1.15
			st.append_from(s, 0, Transform3D(Basis.from_scale(Vector3(size, size, size * stretch)), Vector3.ZERO))
			m = st.commit()
	_meshes[kind] = m
	return m


static func _material(key: String, color: Color, glow: float, trail: bool) -> Material:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color, color.a if trail else 1.0) if key != "shadow" else color
	m.roughness = 0.05 if key != "boulder" else 0.9
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = glow
	if trail:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		if key.begins_with("trail_"):
			m.albedo_color = Color(color, 0.45)
	if key == "stinger" or key == "barb_stuck":
		m.albedo_color = Color(0.12, 0.1, 0.08) if key == "stinger" else color
	_mats[key] = m
	return m
