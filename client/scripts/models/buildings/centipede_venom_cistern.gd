## Venom Cistern (mutation: Venom Spitter, Spore Mortar): a tall curved
## gland-like sac of translucent chitin on a segmented stalk, full of orange
## venom, dripping into a stone basin.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const C := preload("res://scripts/models/buildings/centipede_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := C.root("VenomCistern", size)
	var b := r.body
	B.mound(b, "cent_cist_base", PackedVector2Array([Vector2(1.6, 0), Vector2(1.3, 0.3), Vector2(0.6, 0.45), Vector2(0, 0.47)]), B.basalt(), 0.2, 5)
	# Segmented stalk curving up and forward.
	var stalk := [Vector3(0.3, 0.4, 0.5), Vector3(0.3, 1.0, 0.45), Vector3(0.2, 1.6, 0.25), Vector3(0.05, 2.1, -0.05)]
	for i in stalk.size():
		B.part(b, B.mesh("cent_cist_ring", func(): return Kit.ellipsoid(Vector3(0.32, 0.25, 0.32), Callable(), 0.6, 8, 12)),
				C.band(team) if i % 2 == 1 else C.ring(), stalk[i])
	var sac := B.part(b, B.mesh("cent_cist_sac", func(): return Kit.ellipsoid(Vector3(0.65, 0.95, 0.6),
			func(t: float) -> float: return 0.7 + 0.3 * sin(t * PI), 0.7, 14, 16)), B.sac(C.VENOM, Color(0.4, 0.15, 0.05), 0.8),
			Vector3(0.0, 2.75, -0.25), Basis(Vector3.RIGHT, 0.35))
	r.add_motion(sac, "pulse", 0.04, 1.2)
	B.part(b, B.mesh("cent_cist_drip", func(): return Kit.tube(PackedVector3Array([Vector3(0, 2.0, -0.7), Vector3(0, 1.0, -1.1),
			Vector3(0, 0.3, -1.3)]), PackedFloat32Array([0.05, 0.035, 0.02]), 5)), B.glow(C.VENOM, 2.0), Vector3.ZERO)
	B.part(b, B.mesh("cent_cist_basin", func(): return Kit.lathe(PackedVector2Array([Vector2(0.55, 0), Vector2(0.55, 0.25), Vector2(0.45, 0.27),
			Vector2(0.0, 0.15)]), 12, 0.05, 2)), B.stone(), Vector3(0, 0, -1.35))
	B.part(b, B.mesh("cent_cist_pool", func(): return Kit.ellipsoid(Vector3(0.44, 0.03, 0.44))), B.glow(C.VENOM, 1.8), Vector3(0, 0.22, -1.35))
	B.light(b, C.VENOM, 1.2, 4.0, Vector3(0, 2.6, -0.3))
	return r
