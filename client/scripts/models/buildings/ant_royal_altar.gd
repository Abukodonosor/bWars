## Royal Altar (summons the queen hero): a stepped soil ziggurat with a
## golden royal egg glowing on top, team banners at the corners.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("RoyalAltar", size, "ants")
	var b := r.body
	var glow_c: Color = B.GLOW.royal
	for k in 3:
		var w := 1.8 - k * 0.5
		B.part(b, B.mesh("altar_step_%d" % k, func(): return Kit.lathe(PackedVector2Array([Vector2(w, 0), Vector2(w * 0.97, 0.38),
				Vector2(w * 0.9, 0.42), Vector2(0.0, 0.42)]), 4, 0.04, k)), B.soil(k % 2 == 1), Vector3(0, k * 0.4, 0),
				Basis(Vector3.UP, PI * 0.25))
	var egg := B.part(b, B.mesh("altar_egg", func(): return Kit.ellipsoid(Vector3(0.38, 0.55, 0.38),
			func(t: float) -> float: return 0.75 + 0.25 * t, 0.9, 14, 16)), B.sac(glow_c, Color(0.95, 0.85, 0.55), 0.8),
			Vector3(0, 1.75, 0))
	r.add_motion(egg, "pulse", 0.04, 1.2)
	B.light(b, glow_c, 1.2, 3.5, Vector3(0, 2.2, 0))
	for i in 4:
		var a := PI * 0.25 + i * PI * 0.5
		B.banner(r, b, Vector3(cos(a) * 1.45, 0.4, sin(a) * 1.45), team, 1.0)
	return r
