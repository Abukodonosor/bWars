## Ambush Burrow (mutation, ambusher: Spiderling -> Trapdoor Spider).
## Brief: almost flat, a round trapdoor lid hinged half open over a
## silk-lined pit, a few trip-lines fanning out, dim violet glow from the
## pit. Low profile: reads as hidden.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("AmbushBurrow", size, "spiders")
	var b := r.body
	B.mound(b, "ambush_lip", PackedVector2Array([Vector2(1.9, 0), Vector2(1.6, 0.2), Vector2(1.15, 0.32),
			Vector2(1.0, 0.22), Vector2(0.95, 0.1)]), B.soil(true), 0.18, 77)
	B.part(b, B.mesh("ambush_hole", func(): return Kit.ellipsoid(Vector3(1.0, 0.03, 1.0))), B.hole(), Vector3(0, 0.1, 0))
	B.part(b, B.mesh("ambush_glow", func(): return Kit.ellipsoid(Vector3(0.55, 0.02, 0.55))), B.glow(B.VIOLET, 0.8), Vector3(0, 0.12, 0))
	B.part(b, B.mesh("ambush_lining", func(): return B._ring_xz(0.98, 0.08)), B.silk(), Vector3(0, 0.14, 0))
	var hinge := Node3D.new()
	hinge.position = Vector3(0, 0.18, 0.95)
	b.add_child(hinge)
	B.part(hinge, B.mesh("ambush_lid", func(): return Kit.ellipsoid(Vector3(1.05, 0.12, 1.05),
			func(t: float) -> float: return 0.95 + 0.05 * sin(t * PI), 0.6, 10, 18)), B.soil(), Vector3(0, 0, -0.98))
	B.part(hinge, B.mesh("ambush_lid_moss", func(): return Kit.ellipsoid(Vector3(0.7, 0.08, 0.7))),
			B.Mat.matte(Color(0.25, 0.4, 0.15), {"mottling": 0.5, "mottle_scale": 12.0}), Vector3(0.1, 0.08, -0.9))
	B.part(hinge, B.mesh("ambush_lid_mark", func(): return B._ring_xz(0.35, 0.05)), B.team_silk(team), Vector3(0, 0.12, -0.98))
	hinge.basis = Basis(Vector3.RIGHT, 0.75)   # lid propped half open
	r.add_motion(hinge, "bob", 0.02, 0.7)
	# Trip-lines fanning out from the rim to small pegs.
	for i in 5:
		var a := -PI * 0.5 + (float(i) - 2.0) * 0.45
		var rim := Vector3(cos(a), 0.2, sin(a)) * 1.0
		B.strand(b, rim, Vector3(cos(a) * 2.2, 0.03, sin(a) * 2.2), 0.04, 0.012)
	return r
