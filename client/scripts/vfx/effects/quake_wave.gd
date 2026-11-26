## Ground shock: a ragged dust wave rolling out to the radius with dirt
## thrown up along it. Table "rings" > 1 sends staggered waves (roar).
## Also used for building collapses.
extends "res://scripts/vfx/vfx_effect.gd"

const MAX_RINGS := 3

var _waves: Array[MeshInstance3D] = []
var _dust: GPUParticles3D
var _rings := 1


func _build() -> void:
	_rings = clampi(int(params.get("rings", 1)), 1, MAX_RINGS)
	for i in _rings:
		var w := Kit.ground(Kit.Pattern.DUST, Color.WHITE, 0.8, 0.06)
		add_child(w)
		_waves.append(w)
	_dust = Kit.particles({"amount": 40, "lifetime": 0.8, "ring": 1.0, "dir": Vector3(0, 1, 0),
		"spread": 35.0, "vel": [1.0, 3.0], "gravity": Vector3(0, -5.0, 0), "damping": 1.5,
		"scale": [0.7, 1.6], "size": 0.3, "additive": false}, particle_mul)
	add_child(_dust)


func _start(_ctx: Dictionary) -> void:
	for w in _waves:
		Kit.set_color(w, color)
		w.scale = Vector3(0.01, 1, 0.01)
	var pm := _dust.process_material as ParticleProcessMaterial
	pm.emission_ring_radius = radius * 0.5
	pm.emission_ring_inner_radius = radius * 0.3
	if age >= 0.0:
		_on_delay_done()


func _on_delay_done() -> void:
	Kit.emit(_dust, color.darkened(0.25))


func _update(_delta: float) -> void:
	for i in _waves.size():
		var t := clampf((progress() - i * 0.18) / 0.7, 0.0, 1.0)
		var s := maxf(radius * (1.0 - pow(1.0 - t, 2.0)), 0.01)
		_waves[i].scale = Vector3(s, 1, s)
		Kit.set_fade(_waves[i], (1.0 - t) * (1.0 if t > 0.0 else 0.0))
