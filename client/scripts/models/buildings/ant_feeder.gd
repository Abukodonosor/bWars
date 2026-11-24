## Feeder (resource drop-off): an open bowl of packed soil heaped with seeds,
## berries and crumbs, under a leaf canopy on twig posts.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("AntFeeder", size, "ants")
	var b := r.body
	var bowl := PackedVector2Array([Vector2(1.9, 0), Vector2(1.85, 0.3), Vector2(1.6, 0.5), Vector2(1.35, 0.42),
		Vector2(1.0, 0.2), Vector2(0.0, 0.15)])
	B.mound(b, "feeder_bowl", bowl, B.soil(), 0.12, 31)
	# The heap: seeds and berry chunks piled in the middle.
	var seed_m := B.Mat.matte(Color(0.82, 0.66, 0.38), {"roughness": 0.5, "rim": 0.4})
	var berry := B.Mat.chitin(Color(0.55, 0.06, 0.14), Color.WHITE, 0.0, {"roughness": 0.3, "clearcoat": 0.8,
			"pitting": 0.8, "pit_scale": 14.0, "translucency": 0.6})
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	for i in 26:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * 0.9
		var y := 0.2 + (1.0 - d / 0.9) * 0.45 * rng.randf_range(0.6, 1.0)
		if i % 6 == 0:
			B.part(b, B.mesh("feeder_berry", func(): return Kit.ellipsoid(Vector3.ONE * 0.16)), berry, Vector3(cos(a) * d, y, sin(a) * d))
		else:
			B.part(b, B.mesh("feeder_seed", func(): return Kit.ellipsoid(Vector3(0.08, 0.06, 0.14))), seed_m,
					Vector3(cos(a) * d, y, sin(a) * d), Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, 0.4))
	# Canopy leaf on three posts, team-coloured edge.
	for i in 3:
		var a := float(i) / 3 * TAU + 0.5
		B.part(b, B.mesh("feeder_post", func(): return Kit.tube(PackedVector3Array([Vector3.ZERO, Vector3(0, 1.6, 0)]),
				PackedFloat32Array([0.06, 0.04]), 6)), B.wood(), Vector3(cos(a) * 1.5, 0.2, sin(a) * 1.5))
	B.part(b, B.mesh("feeder_canopy", func(): return B.leaf(1.9, 1.1)), B.Mat.matte(Color(0.3, 0.5, 0.16),
			{"translucency": 0.7, "roughness": 0.55, "band_freq": 9.0, "band_axis": Vector3(1, 0, 0), "band_strength": 0.15}),
			Vector3(0, 1.85, 0), Basis(Vector3.RIGHT, 0.15))
	B.part(b, B.mesh("feeder_rim", func(): return B._ring_xz(1.62, 0.07)), B.team_plate(team), Vector3(0, 0.5, 0))
	return r
