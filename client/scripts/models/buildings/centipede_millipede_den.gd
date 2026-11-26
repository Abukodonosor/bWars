## Millipede Den (mutation: Bloat and Armored Millipedes): a long low mound
## of heaped rotting bark with several curled-up millipedes like wheels half
## buried in it, pale gold glow between the coils, team bands on the coils.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const C := preload("res://scripts/models/buildings/centipede_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := C.root("MillipedeDen", size)
	var b := r.body
	var heap := B.mound(b, "cent_den_heap", PackedVector2Array([Vector2(1.95, 0), Vector2(1.7, 0.4), Vector2(1.0, 0.75), Vector2(0, 0.8)]), C.rot(), 0.3, 29)
	heap.scale = Vector3(1.0, 1.0, 0.6)
	var plate := B.mesh("cent_den_coilplate", func(): return Kit.ellipsoid(Vector3(0.17, 0.15, 0.1), Callable(), 0.6, 8, 10))
	for c in [[Vector3(-1.0, 0.5, 0.1), 0.55, 0.3], [Vector3(0.1, 0.65, -0.1), 0.65, -0.2], [Vector3(1.05, 0.45, 0.15), 0.5, 0.5]]:
		var centre: Vector3 = c[0]
		var rad: float = c[1]
		for k in 14:
			var a := float(k) / 14.0 * TAU
			var p := centre + Basis(Vector3.UP, c[2]) * Vector3(cos(a) * rad, sin(a) * rad, 0)
			if p.y < 0.15:
				continue
			B.part(b, plate, C.band(team) if k % 4 == 0 else C.ring(), p, Basis(Vector3.UP, c[2]) * Basis(Vector3.BACK, a))
		B.gem(r, b, centre + Vector3(0, 0, 0.05), 0.12, B.glow(C.SPORE, 1.5), rad * 5.0)
	B.entrance(b, Vector3(0.5, 0, -1.05), 0.0, 0.45, 0.5, null, C.rot())
	B.light(b, C.SPORE, 0.9, 3.5, Vector3(0, 1.0, 0))
	return r
