## Food resource node: leaves heaped with berries, seeds, dew and a honey
## drop. Untinted (neutral).
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(_team := Color.WHITE, _size := 1.0) -> Node3D:
	var r := B.root("FoodNode", 1.0, "neutral")
	var b := r.body
	var leaf_m := B.Mat.matte(Color(0.26, 0.5, 0.14), {"roughness": 0.5, "specular": 0.45, "rim": 0.35,
			"band_freq": 9.0, "band_axis": Vector3(1, 0, 0), "band_strength": 0.15, "translucency": 0.6,
			"clearcoat": 0.4, "clearcoat_roughness": 0.25})
	# Drupelet bumps and light through the skin: fruit, not glass marbles.
	var berry_m := B.Mat.chitin(Color(0.55, 0.06, 0.14), Color.WHITE, 0.0, {"roughness": 0.3, "clearcoat": 0.8,
			"clearcoat_roughness": 0.1, "mottling": 0.12, "rim": 0.3, "rim_tint": 0.8, "pitting": 0.8, "pit_scale": 14.0,
			"translucency": 0.6})
	var berry2_m := B.Mat.chitin(Color(0.25, 0.07, 0.3), Color.WHITE, 0.0, {"roughness": 0.3, "clearcoat": 0.8,
			"clearcoat_roughness": 0.1, "mottling": 0.12, "rim": 0.3, "rim_tint": 0.8, "pitting": 0.8, "pit_scale": 14.0,
			"translucency": 0.5})
	var seed_m := B.Mat.matte(Color(0.82, 0.66, 0.38), {"roughness": 0.5, "rim": 0.4})
	var honey_m := B.Mat.glow(Color(1.0, 0.65, 0.15), 0.5, {"base_color": Color(0.9, 0.55, 0.1), "fresnel_glow": 1.5})
	var dew_m := B.Mat.chitin(Color(0.6, 0.75, 0.8), Color.WHITE, 0.0, {"roughness": 0.02, "clearcoat": 1.0,
			"clearcoat_roughness": 0.0, "specular": 1.0, "rim": 0.6, "rim_tint": 0.2, "mottling": 0.0,
			"paint_gradient": 0.0, "translucency": 0.8})
	for l in [[0.0, 1.0], [2.3, 0.8], [4.2, 0.75]]:
		B.part(b, B.mesh("food_leaf", func(): return B.leaf(1.0, 0.5)), leaf_m, Vector3(0, 0.03, 0),
				Basis(Vector3.UP, l[0]).scaled(Vector3.ONE * l[1]))
	var berries := [[Vector3(0, 0.3, 0), 0.3, 0], [Vector3(0.38, 0.22, 0.12), 0.22, 1],
		[Vector3(-0.3, 0.22, 0.2), 0.24, 0], [Vector3(0.05, 0.2, -0.38), 0.2, 1],
		[Vector3(0.12, 0.6, 0.05), 0.2, 0], [Vector3(-0.2, 0.48, -0.15), 0.18, 1]]
	for be in berries:
		B.part(b, B.mesh("berry_%s" % be[1], func(): return Kit.ellipsoid(Vector3.ONE * be[1])),
				berry_m if be[2] == 0 else berry2_m, be[0])
	for i in 7:
		var a := float(i) / 7 * TAU
		B.part(b, B.mesh("seed", func(): return Kit.ellipsoid(Vector3(0.08, 0.06, 0.14))), seed_m,
				Vector3(cos(a) * 0.62, 0.08, sin(a) * 0.62), Basis(Vector3.UP, a * 1.7).rotated(Vector3.FORWARD, 0.3))
	for d in [Vector3(0.55, 0.06, 0.25), Vector3(-0.45, 0.06, -0.4), Vector3(0.1, 0.06, 0.7), Vector3(-0.7, 0.05, 0.1)]:
		B.part(b, B.mesh("dew", func(): return Kit.ellipsoid(Vector3(0.045, 0.03, 0.045), Callable(), 1.0, 6, 8)), dew_m, d)
	var drop := B.part(b, B.mesh("honey", func(): return Kit.ellipsoid(Vector3(0.14, 0.18, 0.14),
			func(t: float) -> float: return 0.6 + 0.4 * t)), honey_m, Vector3(0.5, 0.18, -0.35), Basis(Vector3.RIGHT, -PI * 0.5))
	r.add_motion(drop, "pulse", 0.05, 2.5)
	return r
