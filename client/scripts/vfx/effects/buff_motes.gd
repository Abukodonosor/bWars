## Buff / debuff motes: glowing motes spiralling around the unit plus a faint
## ring at its feet, coloured by what the buff does (stat colour for buffs,
## the spell's colour for debuffs and damage over time). Buffs drift up,
## debuffs sink. Motes are moved in code (a few billboards), so the swirl is
## exact and cheap.
extends "res://scripts/vfx/vfx_effect.gd"

const MAX_MOTES := 6
const FADE_IN := 0.25

var _motes: Array[MeshInstance3D] = []
var _ring: MeshInstance3D
var _debuff := false
var _phase := 0.0


func _build() -> void:
	for i in maxi(2, int(round(MAX_MOTES * particle_mul))):
		var m := Kit.billboard(Kit.Shape.GLOW, Color.WHITE)
		m.scale = Vector3.ONE * 0.2
		add_child(m)
		_motes.append(m)
	_ring = Kit.ground(Kit.Pattern.AURA, Color.WHITE, 0.85, 0.06)
	add_child(_ring)


func _start(ctx: Dictionary) -> void:
	_debuff = bool(ctx.get("debuff", false))
	_phase = randf() * TAU
	var c := color if not _debuff else color.darkened(0.15)
	for m in _motes:
		Kit.set_color(m, c)
	Kit.set_color(_ring, Color(c.r, c.g, c.b, 0.6))
	var r := radius * 1.5
	_ring.scale = Vector3(r, 1, r)


func _update(_delta: float) -> void:
	var f := minf(age / FADE_IN, 1.0) * life_fade()
	var n := _motes.size()
	var r := radius * 1.25 + 0.15
	var dir := -1.0 if _debuff else 1.0
	for i in n:
		var k := float(i) / n
		var a := _phase + age * 2.4 + k * TAU
		var cycle := fmod(age * 0.5 + k, 1.0)
		var h := 0.2 + (cycle if not _debuff else 1.0 - cycle) * 1.4
		var m := _motes[i]
		m.position = Vector3(cos(a) * r, h, sin(a) * r)
		var twinkle := 0.75 + 0.25 * sin(age * 9.0 + i * 2.1)
		m.scale = Vector3.ONE * 0.2 * twinkle
		Kit.set_fade(m, f * sin(cycle * PI))
	Kit.set_fade(_ring, f * 0.5)
	_ring.rotation.y = age * 0.8 * dir
