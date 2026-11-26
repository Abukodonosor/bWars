## Generic AoE marker: a ring that sweeps out to the spell radius over a
## brief filled flash, with sparks thrown up along the edge.
extends "res://scripts/vfx/vfx_effect.gd"

var _ring: MeshInstance3D
var _fill: MeshInstance3D
var _edge: GPUParticles3D


func _build() -> void:
	_fill = Kit.ground(Kit.Pattern.AURA, Color.WHITE, 0.92, 0.05)
	add_child(_fill)
	_ring = Kit.ground(Kit.Pattern.RING, Color.WHITE, 0.9, 0.07)
	add_child(_ring)
	_edge = Kit.particles({"amount": 30, "lifetime": 0.5, "ring": 1.0, "dir": Vector3.UP, "spread": 15.0,
		"vel": [1.0, 2.5], "gravity": Vector3(0, -3.0, 0), "size": 0.12, "shrink": true}, particle_mul)
	add_child(_edge)


func _start(_ctx: Dictionary) -> void:
	Kit.set_color(_ring, color)
	Kit.set_color(_fill, color)
	_scale_edge()
	if age >= 0.0:
		_on_delay_done()


func _on_delay_done() -> void:
	Kit.emit(_edge, color)


func _update(_delta: float) -> void:
	var t := progress()
	var ease_t := 1.0 - pow(1.0 - minf(t * 1.6, 1.0), 3.0)
	var s := radius * (0.2 + 0.8 * ease_t)
	_ring.scale = Vector3(s, 1, s)
	_fill.scale = Vector3(radius, 1, radius)
	Kit.set_fade(_ring, life_fade())
	Kit.set_fade(_fill, maxf(0.6 - t, 0.0) * life_fade())


func _scale_edge() -> void:
	(_edge.process_material as ParticleProcessMaterial).emission_ring_radius = radius
	(_edge.process_material as ParticleProcessMaterial).emission_ring_inner_radius = radius * 0.9
