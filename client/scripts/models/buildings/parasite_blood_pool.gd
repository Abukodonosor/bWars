## Blood Pool (parasite food drop-off): a pulsing pool of blood in a fleshy
## rim ringed by swollen veins; bubbles rise and pop on the surface.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")
const F := preload("res://scripts/models/buildings/food_kit.gd")

const BLOOD := Color("ff1a10")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("BloodPool", size, "ants")
	var b := r.body
	var flesh := B.Mat.matte(Color(0.74, 0.5, 0.48), {"translucency": 0.6, "roughness": 0.35, "clearcoat": 0.6,
			"mottle_scale": 7.0, "mottling": 0.45, "emission_color": Color(0.6, 0.05, 0.05), "fresnel_glow": 0.25, "rim": 0.45})
	F.basin(b, "blood_rim", 1.85, 0.34, flesh, 13)
	var pool := F.surface(b, "blood_surface", 1.3, 0.16, B.Mat.glow(BLOOD, 0.7, {"base_color": Color(0.45, 0.02, 0.03),
			"roughness": 0.05, "clearcoat": 1.0}))
	r.add_motion(pool, "pulse", 0.03, 1.4)
	# Veins: dark swollen tubes over the rim, every other one team-tinted.
	var vein := B.Mat.glow(Color(0.7, 0.05, 0.08), 0.4, {"base_color": Color(0.32, 0.04, 0.08), "roughness": 0.3,
			"clearcoat": 0.8})
	for i in 10:
		var a := float(i) / 10.0 * TAU
		var o := Vector3(cos(a), 0, sin(a))
		B.part(b, B.mesh("blood_vein_%d" % (i % 3), func(): return Kit.tube(PackedVector3Array([Vector3(0, 0, 0),
				Vector3(0, 0.22, -0.25), Vector3(0, 0.3, -0.5), Vector3(0, 0.18, -0.75)]),
				PackedFloat32Array([0.05, 0.06 + 0.01 * (i % 3), 0.045, 0.02]), 6)),
				B.team_plate(team) if i % 5 == 0 else vein, o * 1.95, Basis(Vector3.UP, -a + PI * 0.5))
	for k in 5:
		var at := Vector3(sin(k * 2.3) * 0.8, 0.2, cos(k * 2.3) * 0.8)
		var bub := B.gem(r, b, at, 0.05 + 0.02 * (k % 2), B.glow(Color(1.0, 0.3, 0.25), 0.8), k * 1.1)
		r.add_motion(bub, "bob", 0.05, 1.2 + k * 0.2, k)
	F.item(b, "parasites", Vector3(0.0, 0.3, 0.0), 2.5)
	B.light(b, BLOOD, 0.9, 3.0, Vector3(0, 0.8, 0))
	return F.finish(r)
