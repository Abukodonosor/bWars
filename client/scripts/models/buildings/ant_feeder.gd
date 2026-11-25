## Feeder (ant economy: second drop-off, +30 food a minute).
## Brief: a small rounded mound topped by an open trough of glossy amber
## nectar, with seed and leaf piles leaning on its sides; the nectar glows.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("AntFeeder", size, "ants")
	var b := r.body
	B.mound(b, "feeder_mound", PackedVector2Array([Vector2(1.5, 0), Vector2(1.45, 0.4), Vector2(1.15, 0.85), Vector2(0.95, 0.95),
			Vector2(0.85, 0.85), Vector2(0.0, 0.75)]), B.soil(), 0.12, 31)
	B.part(b, B.mesh("feeder_nectar", func(): return Kit.ellipsoid(Vector3(0.85, 0.06, 0.85))),
			B.Mat.glow(Color(1.0, 0.68, 0.18), 0.9, {"base_color": Color(0.9, 0.55, 0.1), "roughness": 0.04, "clearcoat": 1.0,
				"fresnel_glow": 1.2, "translucency": 0.9}), Vector3(0, 0.86, 0))
	B.part(b, B.mesh("feeder_rim", func(): return B._ring_xz(0.95, 0.08)), B.team_plate(team), Vector3(0, 0.92, 0))
	var seed_m := B.Mat.matte(Color(0.82, 0.66, 0.38), {"roughness": 0.5, "rim": 0.4})
	var leaf_m := B.Mat.matte(Color(0.3, 0.5, 0.16), {"translucency": 0.7, "roughness": 0.55})
	for pile in [[0.6, 1.0], [2.4, 0.8], [4.1, 0.9]]:
		var a: float = pile[0]
		var base := Vector3(cos(a) * 1.45, 0, sin(a) * 1.45)
		var rng := RandomNumberGenerator.new()
		rng.seed = int(a * 10.0)
		for i in 9:
			var p := base + Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(0.05, 0.45) * pile[1], rng.randf_range(-0.3, 0.3))
			B.part(b, B.mesh("feeder_seed", func(): return Kit.ellipsoid(Vector3(0.08, 0.06, 0.14))), seed_m, p,
					Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, 0.5))
		B.part(b, B.mesh("feeder_leaf", func(): return B.leaf(0.6, 0.3)), leaf_m, base + Vector3(0, 0.35, 0),
				Basis(Vector3.UP, -a) * Basis(Vector3.BACK, 1.1))
	B.light(b, Color(1.0, 0.68, 0.18), 0.8, 3.0, Vector3(0, 1.4, 0))
	return r
