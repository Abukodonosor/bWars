## Tunnel Mouth (yellow utility: a cheap extra entrance on the network).
## Brief: a single reinforced shaft with a raised wax-ringed collar and a
## small glowing lantern beetle perched on the rim, sulphur glow. Clearly a
## network node, tidier than the plain Tunnel Entrance.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("TunnelMouth", size, "ants")
	var b := r.body
	var sulphur: Color = B.SULPHUR
	var wax := B.Mat.chitin(Color(0.95, 0.8, 0.3), Color.WHITE, 0.0, {"roughness": 0.35, "clearcoat": 0.6, "translucency": 0.6})
	B.mound(b, "mouth_base", PackedVector2Array([Vector2(1.3, 0), Vector2(1.1, 0.25), Vector2(0.0, 0.3)]), B.soil(), 0.15, 71)
	# Raised collar: three stacked wax rings around the shaft.
	for k in 3:
		B.part(b, B.mesh("mouth_collar", func(): return B._ring_xz(0.68, 0.11)), wax if k != 1 else B.team_plate(team),
				Vector3(0, 0.3 + k * 0.18, 0))
	B.part(b, B.mesh("mouth_shaft", func(): return Kit.ellipsoid(Vector3(0.6, 0.03, 0.6))), B.hole(), Vector3(0, 0.62, 0))
	B.part(b, B.mesh("mouth_deep", func(): return Kit.ellipsoid(Vector3(0.3, 0.02, 0.3))), B.glow(sulphur, 0.9), Vector3(0, 0.64, 0))
	# Lantern beetle on the rim.
	var beetle := Node3D.new()
	beetle.position = Vector3(0.62, 0.86, 0.1)
	b.add_child(beetle)
	B.part(beetle, B.mesh("lantern_body", func(): return Kit.ellipsoid(Vector3(0.12, 0.08, 0.16))), B.chitin(team), Vector3.ZERO)
	var lamp := B.gem(r, beetle, Vector3(0, 0.02, 0.17), 0.09, B.glow(sulphur, 4.0))
	lamp.name = "Lantern"
	B.light(b, sulphur, 0.8, 3.0, Vector3(0.6, 1.1, 0.2))
	return r
