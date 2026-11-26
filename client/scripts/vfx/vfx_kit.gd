## Node builders shared by every effect: ground decals, billboards, beams,
## particles and lights. Effects call these from _build() only, so all
## allocation happens when a pool grows, never per frame. Meshes, shaders and
## particle draw materials are cached and shared; each node that animates its
## own uniforms (fade, colour) gets its own ShaderMaterial.
extends RefCounted

const GROUND_SHADER := preload("res://assets/vfx/shaders/ground_fx.gdshader")
const BILLBOARD_SHADER := preload("res://assets/vfx/shaders/billboard_fx.gdshader")
const BEAM_SHADER := preload("res://assets/vfx/shaders/beam_fx.gdshader")

## ground_fx.gdshader `pattern` values.
enum Pattern { RING, AURA, MIST, WEB, DUST }
## billboard_fx.gdshader `shape` values.
enum Shape { GLOW, PLUS, STAR, SLOW, WEB, STREAK }

const FADE := &"fade"
const COLOR := &"color"
const RING := &"ring"
const WIDTH := &"width"
const SPIN := &"spin"
const SEED := &"seed"

## Lifts ground decals just above the terrain to avoid z-fighting.
const GROUND_LIFT := 0.06

static var _plane: PlaneMesh
static var _quad: QuadMesh
static var _particle_quad: QuadMesh
static var _particle_add: StandardMaterial3D
static var _particle_mix: StandardMaterial3D
static var _alpha_ramp: GradientTexture1D
static var _shrink_curve: CurveTexture


## Flat 2x2 decal (scale it by the radius) using ground_fx.gdshader.
static func ground(pattern: Pattern, c: Color, ring := 0.9, width := 0.08) -> MeshInstance3D:
	if _plane == null:
		_plane = PlaneMesh.new()
		_plane.size = Vector2(2, 2)
	var m := MeshInstance3D.new()
	m.mesh = _plane
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.position.y = GROUND_LIFT
	var mat := ShaderMaterial.new()
	mat.shader = GROUND_SHADER
	mat.set_shader_parameter(&"pattern", int(pattern))
	mat.set_shader_parameter(COLOR, c)
	mat.set_shader_parameter(RING, ring)
	mat.set_shader_parameter(WIDTH, width)
	mat.set_shader_parameter(SEED, randf() * 10.0)
	m.material_override = mat
	return m


## Camera-facing 1x1 sprite (scale it) using billboard_fx.gdshader.
static func billboard(shape: Shape, c: Color) -> MeshInstance3D:
	if _quad == null:
		_quad = QuadMesh.new()
	var m := MeshInstance3D.new()
	m.mesh = _quad
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = BILLBOARD_SHADER
	mat.set_shader_parameter(&"shape", int(shape))
	mat.set_shader_parameter(COLOR, c)
	m.material_override = mat
	return m


## Open cylinder, base at y=0, for light columns, shockwave walls and strands.
static func beam(top_radius: float, bottom_radius: float, height: float, c: Color) -> MeshInstance3D:
	var cyl := CylinderMesh.new()
	cyl.top_radius = top_radius
	cyl.bottom_radius = bottom_radius
	cyl.height = height
	cyl.radial_segments = 16
	cyl.rings = 1
	cyl.cap_top = false
	cyl.cap_bottom = false
	var m := MeshInstance3D.new()
	m.mesh = cyl
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.position.y = height * 0.5
	var mat := ShaderMaterial.new()
	mat.shader = BEAM_SHADER
	mat.set_shader_parameter(COLOR, c)
	m.material_override = mat
	return m


## GPU particles from a spec dictionary (all keys optional):
##   amount, lifetime, one_shot, explosiveness, randomness, dir (Vector3), spread,
##   vel ([min, max]), gravity (Vector3), damping, scale ([min, max]), size,
##   sphere (emission radius), ring (emission ring radius), additive, local,
##   shrink (scale curve to zero over life), orbit (orbit velocity), tangential,
##   flat (flatness: 1 keeps a 180-degree spread in the ground plane).
## `mul` is the quality tier's particle multiplier.
static func particles(spec: Dictionary, mul: float) -> GPUParticles3D:
	_ensure_particle_shared()
	var p := GPUParticles3D.new()
	p.amount = maxi(1, int(round(float(spec.get("amount", 16)) * mul)))
	p.lifetime = float(spec.get("lifetime", 0.8))
	p.one_shot = bool(spec.get("one_shot", true))
	p.explosiveness = float(spec.get("explosiveness", 0.9 if p.one_shot else 0.0))
	p.randomness = float(spec.get("randomness", 0.3))
	p.local_coords = bool(spec.get("local", false))
	p.emitting = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Generous fixed bounds: effects move, and AABB generation is per-frame work.
	p.visibility_aabb = AABB(Vector3(-8, -2, -8), Vector3(16, 14, 16))
	var pm := ParticleProcessMaterial.new()
	pm.direction = spec.get("dir", Vector3.UP)
	pm.spread = float(spec.get("spread", 30.0))
	var vel: Array = spec.get("vel", [1.0, 2.0])
	pm.initial_velocity_min = float(vel[0])
	pm.initial_velocity_max = float(vel[1])
	pm.gravity = spec.get("gravity", Vector3(0, -2.0, 0))
	pm.damping_min = float(spec.get("damping", 0.0))
	pm.damping_max = float(spec.get("damping", 0.0))
	var sc: Array = spec.get("scale", [0.6, 1.0])
	pm.scale_min = float(sc[0])
	pm.scale_max = float(sc[1])
	pm.color_ramp = _alpha_ramp
	if bool(spec.get("shrink", false)):
		pm.scale_curve = _shrink_curve
	if spec.has("ring"):
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		pm.emission_ring_axis = Vector3.UP
		pm.emission_ring_radius = float(spec["ring"])
		pm.emission_ring_inner_radius = float(spec["ring"]) * 0.85
		pm.emission_ring_height = 0.05
	elif spec.has("sphere"):
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = float(spec["sphere"])
	if spec.has("orbit"):
		pm.orbit_velocity_min = float(spec["orbit"])
		pm.orbit_velocity_max = float(spec["orbit"]) * 1.3
	if spec.has("flat"):
		pm.flatness = float(spec["flat"])
	if spec.has("tangential"):
		pm.tangential_accel_min = float(spec["tangential"])
		pm.tangential_accel_max = float(spec["tangential"])
	p.process_material = pm
	var size := float(spec.get("size", 0.15))
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = _particle_add if bool(spec.get("additive", true)) else _particle_mix
	p.draw_pass_1 = q
	return p


## Restarts a one-shot burst (or turns a stream on) in `c`.
static func emit(p: GPUParticles3D, c: Color) -> void:
	(p.process_material as ParticleProcessMaterial).color = c
	if p.one_shot:
		p.restart()
	p.emitting = true


## Restarts a continuous stream in `c`, dropping particles of a previous use.
static func stream(p: GPUParticles3D, c: Color) -> void:
	(p.process_material as ParticleProcessMaterial).color = c
	p.restart()
	p.emitting = true


static func light(c: Color, energy: float, light_range: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = c
	l.light_energy = energy
	l.omni_range = light_range
	l.shadow_enabled = false
	l.visible = false
	return l


static func set_fade(m: MeshInstance3D, v: float) -> void:
	(m.material_override as ShaderMaterial).set_shader_parameter(FADE, v)


static func set_color(m: MeshInstance3D, c: Color) -> void:
	(m.material_override as ShaderMaterial).set_shader_parameter(COLOR, c)


static func set_param(m: MeshInstance3D, param: StringName, v: Variant) -> void:
	(m.material_override as ShaderMaterial).set_shader_parameter(param, v)


static func _ensure_particle_shared() -> void:
	if _particle_add != null:
		return
	_particle_add = _particle_material(BaseMaterial3D.BLEND_MODE_ADD)
	_particle_mix = _particle_material(BaseMaterial3D.BLEND_MODE_MIX)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.6, Color(1, 1, 1, 0.8))
	_alpha_ramp = GradientTexture1D.new()
	_alpha_ramp.gradient = g
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, 0))
	_shrink_curve = CurveTexture.new()
	_shrink_curve.curve = curve


static func _particle_material(blend: BaseMaterial3D.BlendMode) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = blend
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	# Soft round dots from a tiny generated radial gradient (no image assets).
	m.albedo_texture = _dot_texture()
	return m


static func _dot_texture() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	t.width = 32
	t.height = 32
	return t
