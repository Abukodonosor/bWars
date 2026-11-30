## Aphid Pasture (ant food drop-off): a low ring berm of packed soil around
## a mossy grazing bed with a few sap stems; plump aphids graze and shuffle
## on it, herded by the colony, and honeydew drops glow on the leaves.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")
const F := preload("res://scripts/models/buildings/food_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("AphidPasture", size, "ants")
	var b := r.body
	F.basin(b, "pasture", 1.85, 0.32, B.soil(), 31)
	F.surface(b, "pasture_bed", 1.45, 0.08, B.Mat.matte(Color(0.22, 0.36, 0.12), {"mottling": 0.6, "mottle_scale": 9.0,
			"roughness": 0.8, "rim": 0.2}))
	var stem_m := B.Mat.matte(Color(0.34, 0.48, 0.18), {"translucency": 0.5, "roughness": 0.5})
	var leaf_m := B.Mat.matte(Color(0.3, 0.52, 0.16), {"translucency": 0.7, "roughness": 0.55})
	var dew := B.Mat.glow(Color(1.0, 0.72, 0.22), 1.1, {"base_color": Color(0.95, 0.6, 0.12), "roughness": 0.04,
			"clearcoat": 1.0, "translucency": 0.9})
	for i in 3:
		var a := 0.8 + i * 2.1
		var at := Vector3(cos(a) * 0.75, 0.08, sin(a) * 0.75)
		B.part(b, B.mesh("pasture_stem", func(): return Kit.tube(PackedVector3Array([Vector3.ZERO, Vector3(0.05, 0.4, 0),
				Vector3(0.0, 0.75, 0.06)]), PackedFloat32Array([0.07, 0.05, 0.03]), 7)), stem_m, at)
		B.part(b, B.mesh("pasture_leaf", func(): return B.leaf(0.55, 0.3)), leaf_m, at + Vector3(0, 0.6, 0),
				Basis(Vector3.UP, -a) * Basis(Vector3.BACK, 1.0))
		F.drip(r, b, at + Vector3(0.18, 0.52, 0.0), dew, i * 1.7)
	# The herd: aphids grazing on the bed, each shuffling on its own beat.
	for i in 7:
		var a := i * 0.9 + 0.3
		var rad := 0.45 + fmod(i * 0.37, 0.8)
		var at := Vector3(cos(a) * rad, 0.12, sin(a) * rad)
		var aphid := F.item(b, "ants", at, 2.6, -a + PI * 0.5)
		r.add_motion(aphid, "sway" if i % 2 == 0 else "bob", 0.08 if i % 2 == 0 else 0.02, 1.1 + i * 0.13, i * 0.9)
	# Team-capped fence pegs on the berm.
	for i in 8:
		var a := float(i) / 8.0 * TAU + 0.2
		B.part(b, B.mesh("pasture_peg", func(): return Kit.tube(PackedVector3Array([Vector3.ZERO, Vector3(0, 0.32, 0)]),
				PackedFloat32Array([0.05, 0.035]), 6)), B.wood(), Vector3(cos(a) * 1.68, 0.18, sin(a) * 1.68))
		B.part(b, B.mesh("pasture_cap", func(): return Kit.ellipsoid(Vector3(0.06, 0.04, 0.06))), B.team_plate(team),
				Vector3(cos(a) * 1.68, 0.52, sin(a) * 1.68))
	B.light(b, Color(1.0, 0.72, 0.25), 0.6, 3.0, Vector3(0, 0.9, 0))
	return F.finish(r)
