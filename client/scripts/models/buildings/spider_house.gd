## Cocoon Larder (spider_house; supply +10, fewer bigger houses than ants).
## Brief: an arch frame of bone-white struts with a cluster of hanging
## cocoons of different sizes swaying, soft teal glow inside the cocoons.
## Vertical and hanging, the opposite of the flat Fungus Garden.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("CocoonLarder", size, "spiders")
	var b := r.body
	var teal: Color = B.SILK_TEAL
	# Two bone arches crossing at the top.
	for k in 2:
		var path := Kit.smooth_path(PackedVector3Array([Vector3(-1.7, 0, 0), Vector3(-1.5, 1.8, 0), Vector3(0, 2.9, 0), Vector3(1.5, 1.8, 0),
				Vector3(1.7, 0, 0)]), PackedFloat32Array([0.14, 0.11, 0.09, 0.11, 0.14]), 5)
		# No end caps: the arch feet stand on the ground.
		B.part(b, B.mesh("larder_arch", func(): return Kit.tube(path[0], path[1], 8, 0.7, false, false)), B.bone(), Vector3.ZERO,
				Basis(Vector3.UP, k * PI * 0.5 + 0.4))
	var cocoon_m := B.Mat.glow(teal, 0.35, {"base_color": Color(0.85, 0.88, 0.88), "translucency": 0.9, "roughness": 0.7,
		"fresnel_glow": 0.6, "fuzz": 0.3, "fuzz_color": Color(1, 1, 1)})
	var hangs := [[Vector3(0.0, 1.45, 0.0), 0.34, 0.62], [Vector3(0.7, 1.55, 0.35), 0.24, 0.45], [Vector3(-0.65, 1.5, 0.3), 0.26, 0.48],
		[Vector3(0.25, 1.75, -0.6), 0.2, 0.36], [Vector3(-0.35, 1.7, -0.5), 0.18, 0.32], [Vector3(0.5, 1.9, -0.1), 0.15, 0.26]]
	var apex := Vector3(0, 2.85, 0)
	for i in hangs.size():
		var h: Array = hangs[i]
		var c := B.cocoon(b, h[0], h[1], h[2], cocoon_m, apex + (h[0] as Vector3) * Vector3(0.25, 0, 0.25))
		r.add_motion(c, "sway", 0.05, 0.8, i)
	B.part(b, B.mesh("larder_knot", func(): return Kit.ellipsoid(Vector3(0.16, 0.12, 0.16))), B.team_silk(team), apex)
	B.part(b, B.mesh("larder_base", func(): return Kit.lathe(PackedVector2Array([Vector2(1.8, 0), Vector2(1.6, 0.12), Vector2(0.0, 0.08)]),
			16, 0.25, 7)), B.basalt(), Vector3.ZERO)
	B.light(b, teal, 0.7, 3.0, Vector3(0, 1.4, 0))
	return r
