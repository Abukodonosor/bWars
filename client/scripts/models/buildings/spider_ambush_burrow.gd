## Ambush Burrow (mutates spiderlings into trapdoor spiders): almost flat,
## a silk-lined hole under a hinged earthen trapdoor propped half open,
## amber eyes glinting inside. Low silhouette on purpose.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("AmbushBurrow", size, "spiders")
	var b := r.body
	var glow_c: Color = B.GLOW.ambush
	B.mound(b, "ambush_lip", PackedVector2Array([Vector2(1.9, 0), Vector2(1.6, 0.2), Vector2(1.15, 0.32),
			Vector2(1.0, 0.22), Vector2(0.95, 0.1)]), B.soil(true), 0.18, 77)
	B.part(b, B.mesh("ambush_hole", func(): return Kit.ellipsoid(Vector3(1.0, 0.03, 1.0))), B.hole(), Vector3(0, 0.1, 0))
	B.part(b, B.mesh("ambush_lining", func(): return B._ring_xz(0.98, 0.08)), B.silk(), Vector3(0, 0.14, 0))
	# The lid: a thick disc of soil and moss on a silk hinge at the back.
	var hinge := Node3D.new()
	hinge.position = Vector3(0, 0.18, 0.95)
	b.add_child(hinge)
	B.part(hinge, B.mesh("ambush_lid", func(): return Kit.ellipsoid(Vector3(1.05, 0.12, 1.05),
			func(t: float) -> float: return 0.95 + 0.05 * sin(t * PI), 0.6, 10, 18)), B.soil(), Vector3(0, 0, -0.98))
	B.part(hinge, B.mesh("ambush_lid_moss", func(): return Kit.ellipsoid(Vector3(0.7, 0.08, 0.7))),
			B.Mat.matte(Color(0.25, 0.4, 0.15), {"mottling": 0.5, "mottle_scale": 12.0}), Vector3(0.1, 0.08, -0.9))
	B.part(hinge, B.mesh("ambush_lid_mark", func(): return B._ring_xz(0.35, 0.05)), B.team_plate(team), Vector3(0, 0.12, -0.98))
	hinge.basis = Basis(Vector3.RIGHT, 0.95)   # lid swung up, propped open
	r.add_motion(hinge, "bob", 0.02, 0.7)
	for e in [[-0.12, 0.0], [0.12, 0.0], [-0.25, 0.06], [0.25, 0.06]]:
		B.part(b, B.mesh("ambush_eye", func(): return Kit.ellipsoid(Vector3.ONE * 0.05, Callable(), 1.0, 6, 8)), B.glow(glow_c, 3.0),
				Vector3(e[0], 0.12, -0.3 + e[1]))
	return r
