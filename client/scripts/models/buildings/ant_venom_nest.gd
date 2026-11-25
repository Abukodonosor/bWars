## Venom Nest (mutation, ranged: Worker -> Spitter).
## Brief: a tall narrow spout mound like a termite stack, green acid dripping
## down grooves on its sides, acid-green glow at the spout mouth. The tallest
## thin tier-1 ant building.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("VenomNest", size, "ants")
	var b := r.body
	var acid := Color(0.55, 0.95, 0.2)
	var stack := PackedVector2Array([Vector2(1.2, 0), Vector2(1.0, 0.4), Vector2(0.72, 1.2), Vector2(0.55, 2.2),
		Vector2(0.45, 3.0), Vector2(0.55, 3.25), Vector2(0.36, 3.2), Vector2(0.0, 3.0)])
	B.mound(b, "venom_stack", stack, B.soil(), 0.14, 41, Vector3.ZERO, 20)
	# Glowing acid trickling down the grooves.
	for a in [0.3, 1.9, 3.4, 4.9]:
		var pts := PackedVector3Array()
		var rs := PackedFloat32Array()
		for k in 8:
			var y := 3.05 - k * 0.38
			var rr := B.lathe_radius(stack, maxf(y, 0.05)) + 0.02
			pts.append(Vector3(cos(a + k * 0.05) * rr, y, sin(a + k * 0.05) * rr))
			rs.append(0.05 - k * 0.004)
		B.part(b, B.mesh("venom_drip_%s" % a, func(): return Kit.tube(pts, rs, 5)), B.glow(acid, 1.6), Vector3.ZERO)
	B.part(b, B.mesh("venom_mouth", func(): return Kit.ellipsoid(Vector3(0.34, 0.06, 0.34))), B.glow(acid, 3.5), Vector3(0, 3.2, 0))
	var bubble := B.gem(r, b, Vector3(0, 3.35, 0), 0.12, B.sac(acid, Color(0.35, 0.55, 0.12), 0.8))
	r.add_motion(bubble, "bob", 0.06, 1.8)
	B.part(b, B.mesh("venom_band", func(): return B._ring_xz(0.78, 0.07)), B.team_plate(team), Vector3(0, 1.1, 0))
	B.light(b, acid, 1.0, 3.5, Vector3(0, 3.5, 0))
	B.entrance(b, Vector3(0, 0, -1.15), 0.0, 0.3, 0.34, team, B.soil(true))
	return r
