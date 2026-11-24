## Caste Chamber (mutates soldiers into majors): twin brood towers of
## stacked larval pods glowing crimson, joined by an arch over the door.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("CasteChamber", size, "ants")
	var b := r.body
	var glow_c: Color = B.GLOW.caste
	var tower := PackedVector2Array([Vector2(0.75, 0), Vector2(0.7, 0.6), Vector2(0.55, 1.6), Vector2(0.4, 2.2),
		Vector2(0.2, 2.5), Vector2(0.0, 2.55)])
	var pod := B.sac(glow_c, Color(0.85, 0.75, 0.6), 0.5)
	for sx in [-1.0, 1.0]:
		var base := Vector3(sx * 1.0, 0, 0.2)
		B.mound(b, "caste_tower", tower, B.soil(), 0.14, 23, base)
		for k in 5:
			var y := 0.4 + k * 0.42
			var a := k * 1.3 + (0.0 if sx > 0.0 else 0.7)
			var rr := B.lathe_radius(tower, y) + 0.08
			var m := B.part(b, B.mesh("caste_pod", func(): return Kit.ellipsoid(Vector3(0.17, 0.26, 0.17),
					func(t: float) -> float: return 0.9 + 0.1 * sin(t * PI * 5.0), 0.7, 10, 10)), pod,
					base + Vector3(cos(a) * rr, y, sin(a) * rr))
			r.add_motion(m, "pulse", 0.05, 1.8, k + sx)
	B.part(b, B.mesh("caste_bridge", func(): return B._arch(1.0, 1.9, 0.22)), B.soil(true), Vector3(0, 0.22, -0.1))
	B.part(b, B.mesh("caste_crest", func(): return Kit.ellipsoid(Vector3(0.35, 0.22, 0.12))), B.team_plate(team), Vector3(0, 1.95, -0.15))
	B.entrance(b, Vector3(0, 0, -0.3), 0.0, 0.55, 1.1, team, null)
	B.part(b, B.mesh("caste_base", func(): return Kit.lathe(PackedVector2Array([Vector2(2.0, 0), Vector2(1.8, 0.2),
			Vector2(0.0, 0.25)]), 24, 0.2, 2)), B.soil(true), Vector3.ZERO)
	B.light(b, glow_c, 0.9, 3.0, Vector3(0, 1.4, -0.6))
	return r
