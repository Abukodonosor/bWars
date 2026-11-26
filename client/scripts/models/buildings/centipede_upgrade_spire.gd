## Evolution Spire (tier-2 gate, Lacewings): a tall spiral of stacked
## chitin segments twisting upward like a centipede climbing a stick, glassy
## lacewing wings folded at the top, a slow green-cyan pulse.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const C := preload("res://scripts/models/buildings/centipede_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := C.root("EvolutionSpire", size)
	var b := r.body
	B.mound(b, "cent_spire_base", PackedVector2Array([Vector2(1.4, 0), Vector2(1.1, 0.25), Vector2(0.4, 0.35), Vector2(0, 0.35)]), C.mulch(), 0.2, 19)
	B.part(b, B.mesh("cent_spire_stick", func(): return Kit.tube(PackedVector3Array([Vector3.ZERO, Vector3(0.05, 1.8, 0), Vector3(-0.03, 3.6, 0.02)]),
			PackedFloat32Array([0.2, 0.15, 0.08]), 8)), C.rot(), Vector3.ZERO)
	var seg := B.mesh("cent_spire_seg", func(): return Kit.ellipsoid(Vector3(0.26, 0.17, 0.22), func(t: float) -> float: return pow(sin(t * PI), 0.4), 0.6, 8, 10))
	var n := 22
	for i in n:
		var t := float(i) / n
		var a := t * TAU * 2.2
		var rad := lerpf(0.55, 0.25, t)
		B.part(b, seg, C.band(team) if i % 4 == 3 else C.ring(), Vector3(cos(a) * rad, 0.3 + t * 3.2, sin(a) * rad),
				Basis(Vector3.UP, -a) * Basis(Vector3.RIGHT, -0.5))
		if i % 4 == 1:
			B.gem(r, b, Vector3(cos(a) * (rad + 0.2), 0.3 + t * 3.2, sin(a) * (rad + 0.2)), 0.05, B.glow(C.BIO, 2.0), t * 6.0)
	var wing := B.Mat.wing(Color(0.75, 1.0, 0.85), 0.35, 0.9)
	for sx in [-1.0, 1.0]:
		var w := B.part(b, B.mesh("cent_spire_wing", func(): return B.leaf(1.3, 0.45)), wing, Vector3(sx * 0.1, 3.5, 0.1),
				Basis(Vector3.UP, sx * 0.25) * Basis(Vector3.BACK, sx * -1.2) * Basis(Vector3.RIGHT, -0.3))
		w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	B.light(b, C.BIO, 1.0, 4.0, Vector3(0, 3.2, 0))
	return r
