## Night fireflies: blinking green-gold motes drifting low over the ground
## around the camera focus. sky_cycle.gd sets `strength` (0 by day, 1 at full
## night); not created on the Low tier. One GPUParticles3D, amount scaled by
## the preset's particle budget.
extends Node3D

const RenderSettings := preload("res://scripts/render_settings.gd")
const BASE_AMOUNT := 90
const AREA := Vector3(26.0, 1.4, 20.0)

var follow: Node3D
var strength := 0.0:
	set(v):
		strength = v
		if _particles != null:
			_particles.emitting = v > 0.05
			_particles.amount_ratio = clampf(v, 0.0, 1.0)

var _particles: GPUParticles3D


func _ready() -> void:
	_particles = GPUParticles3D.new()
	_particles.amount = RenderSettings.particles(BASE_AMOUNT)
	_particles.lifetime = 6.0
	_particles.preprocess = 3.0
	_particles.emitting = false
	_particles.local_coords = false
	_particles.visibility_aabb = AABB(-AREA, AREA * 2.0 + Vector3(0, 3, 0))
	_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = AREA
	pm.gravity = Vector3.ZERO
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.1
	pm.initial_velocity_max = 0.4
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.6
	pm.turbulence_noise_scale = 3.0
	# Blink: fade in, a couple of pulses, fade out.
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.15, 0.3, 0.45, 0.6, 0.8, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.15), Color(1, 1, 1, 1),
		Color(1, 1, 1, 0.2), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0)])
	var tex := GradientTexture1D.new()
	tex.gradient = ramp
	pm.color_ramp = tex
	_particles.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.09, 0.09)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(2.2, 3.0, 1.05, 1.0)
	quad.material = mat
	_particles.draw_pass_1 = quad
	_particles.position.y = AREA.y + 0.3
	add_child(_particles)
	strength = strength


func _process(_delta: float) -> void:
	if follow != null and strength > 0.05:
		global_position = Vector3(follow.global_position.x, 0.0, follow.global_position.z)
