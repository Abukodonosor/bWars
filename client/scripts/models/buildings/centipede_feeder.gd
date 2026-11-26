## Rot Pit (food drop-off): a sunken pit of mulch and leaf litter with a
## ring of curved chitin ribs around it, pale gold spores rising.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const C := preload("res://scripts/models/buildings/centipede_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := C.root("RotPit", size)
	var b := r.body
	B.part(b, B.mesh("cent_pit_rim", func(): return Kit.lathe(PackedVector2Array([Vector2(1.95, 0), Vector2(1.7, 0.35), Vector2(1.3, 0.4),
			Vector2(1.0, 0.1), Vector2(0, 0.05)]), 24, 0.2, 7)), C.mulch(), Vector3.ZERO)
	for i in 9:
		var a := float(i) / 9.0 * TAU
		B.part(b, B.mesh("cent_pit_rib", func(): return Kit.tube(PackedVector3Array([Vector3.ZERO, Vector3(-0.2, 0.7, 0), Vector3(-0.55, 1.1, 0),
				Vector3(-0.8, 1.05, 0)]), PackedFloat32Array([0.1, 0.08, 0.05, 0.01]), 7)),
				C.band(team) if i % 3 == 0 else C.ring(), Vector3(cos(a) * 1.55, 0.2, sin(a) * 1.55), Basis(Vector3.UP, -a))
	for k in 7:
		var a := k * 2.4
		B.part(b, B.mesh("cent_pit_leaf", func(): return B.leaf(0.5, 0.25)), C.rot(), Vector3(cos(a) * 0.6, 0.12, sin(a) * 0.6),
				Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, -1.4))
	for k in 4:
		var puff := B.gem(r, b, Vector3(sin(k * 1.7) * 0.4, 0.5 + k * 0.25, cos(k * 1.7) * 0.4), 0.07, B.glow(C.SPORE, 1.4), k)
		r.add_motion(puff, "bob", 0.12, 0.7, k * 1.3)
	B.light(b, C.SPORE, 0.8, 3.0, Vector3(0, 0.8, 0))
	return r
