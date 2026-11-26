## Ancestor Coil (hero altar, Brood Carriers): the fossil-white skeleton of a
## giant centipede coiled in a spiral around a flat altar stone, its skull
## resting on top with green-cyan glowing eye sockets.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const C := preload("res://scripts/models/buildings/centipede_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := C.root("AncestorCoil", size)
	var b := r.body
	B.part(b, B.mesh("cent_altar_stone", func(): return Kit.lathe(PackedVector2Array([Vector2(0.8, 0), Vector2(0.85, 0.5), Vector2(0.75, 0.6),
			Vector2(0, 0.62)]), 10, 0.08, 4)), B.stone(), Vector3.ZERO)
	var vert := B.mesh("cent_altar_vert", func(): return Kit.ellipsoid(Vector3(0.2, 0.14, 0.15), func(t: float) -> float: return pow(sin(t * PI), 0.4), 0.6, 8, 10))
	var rib := B.mesh("cent_altar_rib", func(): return Kit.tube(PackedVector3Array([Vector3.ZERO, Vector3(0.25, -0.05, 0), Vector3(0.4, -0.25, 0.05)]),
			PackedFloat32Array([0.04, 0.03, 0.01]), 5))
	var bone_m := C.bone()
	var n := 30
	for i in n:
		var t := float(i) / n
		var a := t * TAU * 1.6
		var rad := lerpf(1.75, 0.95, t)
		var p := Vector3(cos(a) * rad, 0.15 + t * 0.6, sin(a) * rad)
		var yaw := -a - PI * 0.5
		B.part(b, vert, C.band(team) if i % 5 == 4 else bone_m, p, Basis(Vector3.UP, yaw))
		for sx in [-1.0, 1.0]:
			B.part(b, rib, bone_m, p, Basis(Vector3.UP, yaw + (0.0 if sx > 0.0 else PI)))
	# Skull on the altar, eye sockets lit.
	B.part(b, B.mesh("cent_altar_skull", func(): return Kit.ellipsoid(Vector3(0.38, 0.2, 0.42), Callable(), 0.6, 10, 12)), bone_m, Vector3(0, 0.82, 0))
	for sx in [-1.0, 1.0]:
		B.gem(r, b, Vector3(sx * 0.17, 0.92, -0.33), 0.07, B.glow(C.BIO, 2.5), sx)
		B.horn(b, Vector3(sx * 0.15, 0.7, -0.4), sx * 0.3, 0.5, 0.06, bone_m, sx)
	B.light(b, C.BIO, 1.0, 3.5, Vector3(0, 1.4, -0.3))
	return r
