## Venom Den (mutates spiderlings into widows): a dark split boulder with a
## tangle web across the crack and purple venom sacs dripping from it.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("VenomDen", size, "spiders")
	var b := r.body
	var glow_c: Color = B.GLOW.widow
	var dark := B.Mat.matte(Color(0.16, 0.14, 0.18), {"mottle_scale": 3.0, "mottling": 0.3, "pitting": 0.3, "pit_scale": 22.0, "rim": 0.3})
	for sx in [-1.0, 1.0]:
		var m := B.mound(b, "den_half", PackedVector2Array([Vector2(1.1, 0), Vector2(1.05, 0.7), Vector2(0.8, 1.6),
				Vector2(0.4, 2.0), Vector2(0.0, 2.05)]), dark, 0.25, 15, Vector3(sx * 0.85, 0.13, 0.1))
		m.basis = Basis(Vector3.BACK, -sx * 0.12)
	var sheet := B.part(b, B.mesh("den_tangle", func(): return B._orb_web(1.0, 9, 4)), B.silk(), Vector3(0, 1.0, -0.6))
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sac := B.sac(glow_c, Color(0.3, 0.12, 0.35), 0.7)
	for s in [[Vector3(0.0, 1.55, -0.55), 0.24], [Vector3(-0.3, 1.0, -0.6), 0.18], [Vector3(0.28, 0.7, -0.6), 0.2]]:
		var m := B.part(b, B.mesh("den_sac_%s" % s[1], func(): return Kit.ellipsoid(Vector3(s[1], s[1] * 1.4, s[1]),
				func(t: float) -> float: return 0.6 + 0.4 * t, 0.7, 10, 12)), sac, s[0])
		r.add_motion(m, "pulse", 0.05, 1.3, s[1] * 10.0)
	B.part(b, B.mesh("den_pool", func(): return Kit.ellipsoid(Vector3(0.6, 0.03, 0.4))), B.glow(glow_c, 1.4), Vector3(0, 0.04, -1.0))
	# Red hourglass marking in the team colour, painted on the rock.
	for sy in [-1.0, 1.0]:
		B.part(b, B.mesh("den_hourglass", func(): return Kit.ellipsoid(Vector3(0.14, 0.14, 0.03), func(t: float) -> float: return t, 1.0, 6, 8)),
				B.team_plate(team), Vector3(-1.1, 1.0 + sy * 0.14, -0.55), Basis(Vector3.RIGHT, sy * PI * 0.5) * Basis(Vector3.UP, 0.5))
	B.light(b, glow_c, 0.9, 3.0, Vector3(0, 1.2, -1.0))
	return r
