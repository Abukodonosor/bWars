## Fungus Garden (supply): a low, wide chamber with its roof broken open on a
## fungus bed: pale mushroom caps and leaf mulch the colony farms.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("FungusGarden", size, "ants")
	var b := r.body
	# A ring wall of soil, flat-topped, low: reads as a bowl from above.
	var wall := PackedVector2Array([Vector2(2.0, 0), Vector2(1.95, 0.35), Vector2(1.75, 0.6), Vector2(1.45, 0.62),
		Vector2(1.3, 0.4), Vector2(1.2, 0.3)])
	B.mound(b, "fungus_wall", wall, B.soil(), 0.18, 21)
	B.part(b, B.mesh("fungus_bed", func(): return Kit.lathe(PackedVector2Array([Vector2(1.3, 0.28), Vector2(0.8, 0.36),
			Vector2(0.0, 0.4)]), 22, 0.2, 5)), B.Mat.matte(Color(0.42, 0.36, 0.22), {"mottling": 0.5, "mottle_scale": 9.0}),
			Vector3.ZERO)
	# Mushroom caps: pale, slightly translucent, a few big ones for silhouette.
	var cap := B.Mat.matte(Color(0.88, 0.84, 0.72), {"roughness": 0.6, "translucency": 0.7, "rim": 0.4,
			"mottling": 0.2, "mottle_scale": 12.0})
	var stem := B.Mat.matte(Color(0.8, 0.78, 0.7), {"translucency": 0.5})
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	for i in 16:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * 1.05
		var s := rng.randf_range(0.6, 1.4) if i > 2 else 1.9
		var at := Vector3(cos(a) * d, 0.35, sin(a) * d)
		B.part(b, B.mesh("fungus_stem", func(): return Kit.limb(0.35, 0.05, 0.04, 1.0, 7)), stem, at,
				Basis(Vector3.BACK, PI * 0.5).scaled(Vector3.ONE * s))
		B.part(b, B.mesh("fungus_cap", func(): return Kit.ellipsoid(Vector3(0.17, 0.08, 0.17),
				func(t: float) -> float: return 1.0 - 0.15 * t, 0.7, 10, 12)), cap, at + Vector3(0, 0.36 * s, 0),
				Basis.IDENTITY.scaled(Vector3.ONE * s))
	# Leaf cuttings carried in to feed the fungus, with team-coloured leaf tags.
	var leaf := B.Mat.matte(Color(0.28, 0.48, 0.15), {"translucency": 0.6, "roughness": 0.55})
	for i in 5:
		var a := float(i) / 5 * TAU + 0.4
		B.part(b, B.mesh("fungus_leaf", func(): return B.leaf(0.4, 0.2)), leaf if i % 2 == 0 else B.team_plate(team),
				Vector3(cos(a) * 1.55, 0.62, sin(a) * 1.55), Basis(Vector3.UP, -a) * Basis(Vector3.BACK, 0.3))
	B.entrance(b, Vector3(0, 0, -1.98), 0.0, 0.32, 0.3, team, null)
	return r
