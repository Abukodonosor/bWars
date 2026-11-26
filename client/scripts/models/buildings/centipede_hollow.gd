## Hollow (centipede town hall): a rotting hollow log stood on end, ringed
## by three huge segmented chitin arches curling over it like a sleeping
## centipede; green-cyan glow from the knot holes, team colour on the bands.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const C := preload("res://scripts/models/buildings/centipede_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := C.root("Hollow", size)
	var b := r.body
	B.mound(b, "cent_hollow_base", PackedVector2Array([Vector2(2.0, 0), Vector2(1.7, 0.25), Vector2(1.0, 0.4), Vector2(0, 0.42)]), C.mulch(), 0.25, 13)
	C.log_stump(b, "hollow", 0.85, 2.3)
	for k in 3:
		C.arch(b, Vector3.ZERO, k * PI / 3.0 + 0.3, 1.55, 2.0 - k * 0.2, 0.2, 13, team, 3, 0.15 * (k - 1))
	# Knot holes glowing from inside, and the doorway at the front.
	for kh in [[Vector3(0.5, 1.4, -0.6), 0.16], [Vector3(-0.6, 1.0, -0.5), 0.12], [Vector3(0.1, 1.9, -0.75), 0.1]]:
		B.gem(r, b, kh[0], kh[1], B.glow(C.BIO, 2.0), kh[1] * 10.0)
	B.entrance(b, Vector3(0, 0, -0.95), 0.0, 0.45, 0.65, team, C.rot())
	C.fungus_tuft(b, Vector3(0.9, 0.3, 0.7), 5, 0.45, 3)
	C.fungus_tuft(b, Vector3(-1.1, 0.25, 0.3), 4, 0.35, 4)
	B.light(b, C.BIO, 1.2, 4.0, Vector3(0, 2.4, 0))
	return r
