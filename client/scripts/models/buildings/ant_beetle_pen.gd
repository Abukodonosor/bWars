## Beetle Pen (mutation, capital tier 3: Worker -> Rhino Beetle).
## Brief: a big open corral of curved horn-like ribs arching over a sunken
## pit, heavy and low, with deep amber glow rising from the pit. The widest
## ant building after the Hive.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("BeetlePen", size, "ants")
	var b := r.body
	var glow := B.main_glow()
	B.mound(b, "pen_rim", PackedVector2Array([Vector2(2.1, 0), Vector2(2.0, 0.3), Vector2(1.6, 0.42), Vector2(1.35, 0.3),
			Vector2(1.25, 0.08)]), B.soil(), 0.15, 6)
	B.part(b, B.mesh("pen_pit", func(): return Kit.ellipsoid(Vector3(1.3, 0.03, 1.3))), B.hole(), Vector3(0, 0.06, 0))
	B.part(b, B.mesh("pen_pit_glow", func(): return Kit.ellipsoid(Vector3(0.9, 0.02, 0.9))), B.glow(glow, 1.4), Vector3(0, 0.08, 0))
	# Horn-like ribs arching inward over the pit from all sides.
	var horn := B.Mat.chitin(Color(0.12, 0.08, 0.06), team, 0.0, {"roughness": 0.22, "clearcoat": 1.0, "pitting": 0.2})
	for i in 8:
		var a := float(i) / 8 * TAU
		var path := Kit.smooth_path(PackedVector3Array([Vector3(1.8, 0.2, 0), Vector3(1.7, 1.0, 0), Vector3(1.2, 1.55, 0),
				Vector3(0.6, 1.4, 0)]), PackedFloat32Array([0.18, 0.14, 0.09, 0.01]), 4)
		B.part(b, B.mesh("pen_rib", func(): return Kit.tube(path[0], path[1], 9)), horn if i % 2 == 0 else B.team_plate(team),
				Vector3.ZERO, Basis(Vector3.UP, -a))
	B.light(b, glow, 1.2, 4.0, Vector3(0, 0.6, 0))
	return r
