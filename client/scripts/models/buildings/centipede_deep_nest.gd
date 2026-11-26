## Leviathan Deep (capital, tier-3 gate): a wide crater with enormous
## chitin segments arching in and out of the ground like a sea serpent
## surfacing, strong green-cyan glow from the crater. The widest centipede
## building after the Hollow.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const C := preload("res://scripts/models/buildings/centipede_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := C.root("LeviathanDeep", size)
	var b := r.body
	B.part(b, B.mesh("cent_deep_crater", func(): return Kit.lathe(PackedVector2Array([Vector2(2.1, 0), Vector2(1.85, 0.45), Vector2(1.5, 0.5),
			Vector2(1.2, 0.1), Vector2(0, 0.02)]), 28, 0.22, 33)), B.soil(true), Vector3.ZERO)
	B.part(b, B.mesh("cent_deep_glow", func(): return Kit.ellipsoid(Vector3(1.15, 0.05, 1.15))), B.glow(C.BIO, 2.2), Vector3(0, 0.08, 0))
	# The serpent: three humps breaking the surface along an S across the crater.
	C.arch(b, Vector3(-0.9, 0, 0.4), 0.7, 0.7, 1.6, 0.26, 9, team, 3)
	C.arch(b, Vector3(0.3, 0, -0.3), 0.3, 0.75, 2.2, 0.3, 10, team, 3)
	C.arch(b, Vector3(1.2, 0, 0.6), -0.4, 0.5, 1.1, 0.22, 7, team, 3)
	# A horned head rising at the front.
	B.part(b, B.mesh("cent_deep_head", func(): return Kit.ellipsoid(Vector3(0.45, 0.25, 0.55), Callable(), 0.6, 10, 12)), C.ring(),
			Vector3(-0.4, 0.7, -1.4), Basis(Vector3.RIGHT, -0.5))
	for sx in [-1.0, 1.0]:
		B.horn(b, Vector3(-0.4 + sx * 0.25, 0.85, -1.25), sx * 0.4, 0.9, 0.08, C.ring(), sx)
		B.gem(r, b, Vector3(-0.4 + sx * 0.25, 0.85, -1.75), 0.07, B.glow(C.BIO, 2.5), sx)
	B.light(b, C.BIO, 1.6, 5.0, Vector3(0, 1.0, 0))
	return r
