## Tunnel Mouth (yellow ants): a single timber-framed tunnel entrance in a
## small sandy hummock, team lintel above the hole.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("TunnelMouth", size, "ants")
	var b := r.body
	var sand := B.Mat.matte(Color(0.55, 0.42, 0.24), {"mottling": 0.35, "mottle_scale": 3.0})
	B.mound(b, "mouth_hummock", PackedVector2Array([Vector2(1.6, 0), Vector2(1.3, 0.5), Vector2(0.7, 0.9),
			Vector2(0.0, 1.0)]), sand, 0.2, 71, Vector3(0, 0, 0.4))
	B.part(b, B.mesh("mouth_shaft", func(): return Kit.ellipsoid(Vector3(0.6, 0.04, 0.5))), B.hole(), Vector3(0, 0.06, -0.6))
	for sx in [-1.0, 1.0]:
		B.part(b, B.mesh("mouth_post", func(): return Kit.tube(PackedVector3Array([Vector3.ZERO, Vector3(0, 0.95, 0)]),
				PackedFloat32Array([0.08, 0.07]), 6)), B.wood(), Vector3(sx * 0.62, 0, -0.95))
	B.part(b, B.mesh("mouth_lintel", func(): return Kit.limb(1.45, 0.08, 0.08, 1.0, 6)), B.team_plate(team),
			Vector3(-0.72, 0.95, -0.95))
	return r
