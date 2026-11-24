## Beetle Pen (mutates workers into rhino beetles): a round corral of
## sharpened twig stakes around a trampled yard, a giant horn trophy at the
## back and a teal-glowing feeding trough.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("BeetlePen", size, "ants")
	var b := r.body
	var glow_c: Color = B.GLOW.beetle
	B.part(b, B.mesh("pen_yard", func(): return Kit.lathe(PackedVector2Array([Vector2(2.05, 0), Vector2(1.9, 0.12),
			Vector2(0.0, 0.08)]), 28, 0.15, 6)), B.soil(true), Vector3.ZERO)
	B.palisade(b, 1.85, 22, 1.1, -PI * 0.5)
	B.part(b, B.mesh("pen_rail", func(): return B._ring_xz(1.85, 0.05)), B.team_plate(team), Vector3(0, 0.75, 0))
	# Rhino-beetle horn trophy: a huge curved horn on a soil plinth.
	B.mound(b, "pen_plinth", PackedVector2Array([Vector2(0.6, 0), Vector2(0.5, 0.4), Vector2(0.0, 0.45)]), B.soil(), 0.1, 4,
			Vector3(0, 0, 0.9))
	var horn_m := B.Mat.chitin(Color(0.12, 0.08, 0.06), team, 0.0, {"roughness": 0.25, "clearcoat": 1.0, "pitting": 0.2})
	B.horn(b, Vector3(0, 0.4, 0.9), PI, 1.8, 0.28, horn_m, 1.0)
	B.part(b, B.mesh("pen_trough", func(): return Kit.ellipsoid(Vector3(0.5, 0.12, 0.25))), B.glow(glow_c, 1.4), Vector3(0.9, 0.08, 0.0))
	B.light(b, glow_c, 0.8, 2.5, Vector3(0.9, 0.6, 0))
	return r
