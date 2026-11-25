## Silk Loom (mutation, ranged support: Spiderling -> Weaver).
## Brief: a vertical loom, two tall bone posts with taut silk strands strung
## between them like a harp; the strands glow silk teal and team colour runs
## on the cross-thread.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("SilkLoom", size, "spiders")
	var b := r.body
	var teal: Color = B.SILK_TEAL
	for sx in [-1.0, 1.0]:
		B.part(b, B.mesh("loom_post", func(): return Kit.tube(PackedVector3Array([Vector3(0, 0.1, 0), Vector3(0.05, 1.8, 0), Vector3(0, 3.6, 0)]),
				PackedFloat32Array([0.16, 0.12, 0.08]), 8)), B.bone(), Vector3(sx * 1.5, 0, 0))
		B.part(b, B.mesh("loom_post_cap", func(): return Kit.ellipsoid(Vector3(0.15, 0.2, 0.15))), B.bone(), Vector3(sx * 1.5, 3.65, 0))
	# Harp strands: taut, slightly sloped, glowing teal.
	var strand_m := B.glow(teal, 1.6)
	for i in 9:
		var y0 := 0.5 + i * 0.32
		B.part(b, B.mesh("loom_strand_%d" % i, func(): return Kit.tube(PackedVector3Array([Vector3(-1.45, y0, 0), Vector3(1.45, y0 + 0.25, 0)]),
				PackedFloat32Array([0.018, 0.018]), 4, 0.95, false, false)), strand_m, Vector3.ZERO)
	# Team cross-thread woven diagonally through the strands.
	B.part(b, B.mesh("loom_cross", func(): return Kit.tube(PackedVector3Array([Vector3(-1.4, 0.6, 0.03), Vector3(0.0, 1.9, 0.03), Vector3(1.4, 3.2, 0.03)]),
			PackedFloat32Array([0.04, 0.045, 0.04]), 5, 0.9, false, false)), B.team_silk(team), Vector3.ZERO)
	B.mound(b, "loom_base", PackedVector2Array([Vector2(1.9, 0), Vector2(1.6, 0.18), Vector2(0.0, 0.22)]), B.basalt(), 0.25, 8)
	B.light(b, teal, 0.9, 3.5, Vector3(0, 1.9, -0.6))
	return r
