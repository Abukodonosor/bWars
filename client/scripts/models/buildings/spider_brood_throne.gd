## Brood Throne (mutates spiderlings into giant tarantulas): a massive
## stepped seat of stacked stones draped in thick silk, a red-glowing egg
## clutch on the seat and fang pillars at the back.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("BroodThrone", size, "spiders")
	var b := r.body
	var glow_c: Color = B.GLOW.brood
	var stone := B.stone()
	for k in 3:
		var w := 1.95 - k * 0.45
		B.part(b, B.mesh("throne_tier_%d" % k, func(): return Kit.lathe(PackedVector2Array([Vector2(w, 0), Vector2(w * 0.95, 0.45),
				Vector2(w * 0.85, 0.5), Vector2(0.0, 0.5)]), 7, 0.12, k + 3)), stone, Vector3(0, k * 0.48, 0.15 * k))
	var chitin := B.chitin(team, true)
	for sx in [-1.0, 1.0]:
		B.horn(b, Vector3(sx * 1.0, 1.4, 0.9), PI + sx * 0.3, 1.9, 0.2, chitin, sx)
	B.part(b, B.mesh("throne_drape", func(): return B.web_sheet(0.3, 1.5, 1.9, 0.05, 10)), B.silk_sheet(), Vector3(0, 0, 0.2))
	var eggs := B.sac(glow_c, Color(0.9, 0.75, 0.7), 0.6)
	for e in [[Vector3(0, 1.75, 0.3), 0.36], [Vector3(-0.42, 1.65, 0.2), 0.26], [Vector3(0.4, 1.66, 0.25), 0.28]]:
		var m := B.part(b, B.mesh("throne_egg_%s" % e[1], func(): return Kit.ellipsoid(Vector3.ONE * e[1], Callable(), 0.8, 12, 14)),
				eggs, e[0])
		r.add_motion(m, "pulse", 0.04, 1.1, e[1] * 9.0)
	B.part(b, B.mesh("throne_band", func(): return B._ring_xz(1.5, 0.07)), B.team_plate(team), Vector3(0, 0.95, 0.15))
	B.light(b, glow_c, 1.1, 3.5, Vector3(0, 2.3, 0))
	return r
