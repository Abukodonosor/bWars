## Venom Nest (mutates workers into acid spitters): a squat mound sprouting
## swollen, glowing green venom bladders that drip into a sizzling pool.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("VenomNest", size, "ants")
	var b := r.body
	var glow_c: Color = B.GLOW.acid
	var profile := PackedVector2Array([Vector2(1.8, 0), Vector2(1.6, 0.4), Vector2(1.1, 0.75), Vector2(0.0, 0.85)])
	B.mound(b, "venom", profile, B.soil(), 0.22, 41)
	var sac := B.sac(glow_c, Color(0.35, 0.55, 0.12), 0.6)
	var sacs := [[Vector3(0.0, 0.8, 0.1), 0.62], [Vector3(-0.8, 0.55, 0.4), 0.45], [Vector3(0.75, 0.6, 0.35), 0.5],
		[Vector3(0.3, 0.5, -0.75), 0.38], [Vector3(-0.45, 0.45, -0.7), 0.32]]
	for i in sacs.size():
		var s: Array = sacs[i]
		var m := B.part(b, B.mesh("venom_sac_%s" % s[1], func(): return Kit.ellipsoid(Vector3(s[1], s[1] * 1.25, s[1]),
				func(t: float) -> float: return 0.7 + 0.3 * sin(t * PI), 0.7, 14, 16)), sac, s[0])
		r.add_motion(m, "pulse", 0.05, 1.6, i * 1.1)
	# Acid pool at the front, team-coloured chitin rim.
	B.part(b, B.mesh("venom_pool", func(): return Kit.ellipsoid(Vector3(0.6, 0.04, 0.45))), B.glow(glow_c, 1.2), Vector3(0, 0.05, -1.45))
	B.part(b, B.mesh("venom_pool_rim", func(): return B._ring_xz(0.6, 0.07)), B.team_plate(team), Vector3(0, 0.06, -1.45),
			Basis.IDENTITY.scaled(Vector3(1, 1, 0.78)))
	B.light(b, glow_c, 1.0, 3.0, Vector3(0, 1.4, 0))
	B.entrance(b, Vector3(0, 0, -1.6), 0.0, 0.3, 0.3, null, B.soil(true))
	return r
