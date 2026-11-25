## Cocoon Larder (supply): a twig tripod hung with silk-wrapped prey
## bundles of different sizes, over a small silk-lined pit.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("CocoonLarder", size, "spiders")
	var b := r.body
	var apex := Vector3(0, 2.5, 0)
	for i in 3:
		var a := float(i) / 3 * TAU + 0.3
		var foot := Vector3(cos(a) * 1.7, 0, sin(a) * 1.7)
		B.part(b, B.mesh("larder_leg_%d" % i, func(): return Kit.tube(PackedVector3Array([foot, foot.lerp(apex, 0.5) + Vector3(0, 0.1, 0), apex]),
				PackedFloat32Array([0.08, 0.06, 0.05]), 7)), B.wood(), Vector3.ZERO)
	var silk := B.silk()
	var hangs := [[Vector3(0.0, 1.05, 0.0), 0.32, 0.6], [Vector3(0.55, 1.2, 0.3), 0.22, 0.42], [Vector3(-0.5, 1.15, 0.35), 0.24, 0.45],
		[Vector3(0.2, 1.35, -0.5), 0.18, 0.35], [Vector3(-0.3, 1.3, -0.4), 0.16, 0.3]]
	for i in hangs.size():
		var h: Array = hangs[i]
		var c := B.cocoon(b, h[0], h[1], h[2], silk, apex + (h[0] as Vector3) * Vector3(0.3, 0, 0.3))
		r.add_motion(c, "sway", 0.05, 0.9, i)
	# Ground bundles and a team-coloured silk wrap band on the big one.
	B.cocoon(b, Vector3(1.1, 0.25, -0.6), 0.22, 0.25, silk).basis = Basis(Vector3.BACK, PI * 0.5)
	B.part(b, B.mesh("larder_band", func(): return B._ring_xz(0.33, 0.05)), B.team_plate(team), Vector3(0, 1.45, 0))
	B.part(b, B.mesh("larder_pit", func(): return Kit.lathe(PackedVector2Array([Vector2(1.2, 0), Vector2(1.0, 0.15),
			Vector2(0.0, 0.05)]), 20, 0.2, 7)), B.stone(), Vector3.ZERO)
	return r
