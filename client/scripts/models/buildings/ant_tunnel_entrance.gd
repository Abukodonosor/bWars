## Tunnel Entrance (utility: a plain tunnel pair any colony can dig).
## Brief: minimal, a low dirt ring around a dark round hole with two small
## spoil heaps beside it and a faint amber glow deep inside. Deliberately
## humble next to the yellow ants' tunnels.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("TunnelEntrance", size, "ants")
	var b := r.body
	B.mound(b, "tunnel_ring", PackedVector2Array([Vector2(1.6, 0), Vector2(1.4, 0.28), Vector2(1.1, 0.38), Vector2(0.9, 0.3),
			Vector2(0.82, 0.12)]), B.soil(), 0.18, 83)
	B.part(b, B.mesh("tunnel_hole", func(): return Kit.ellipsoid(Vector3(0.86, 0.03, 0.86))), B.hole(), Vector3(0, 0.1, 0))
	B.part(b, B.mesh("tunnel_deep_glow", func(): return Kit.ellipsoid(Vector3(0.4, 0.02, 0.4))), B.glow(B.main_glow(), 0.6),
			Vector3(0, 0.12, 0))
	for s in [[Vector3(1.75, 0, 0.8), 1.0], [Vector3(-1.5, 0, 1.2), 0.75]]:
		B.mound(b, "tunnel_spoil", PackedVector2Array([Vector2(0.55, 0), Vector2(0.4, 0.3), Vector2(0.0, 0.42)]), B.soil(true), 0.3, 5,
				s[0]).scale = Vector3.ONE * s[1]
	B.part(b, B.mesh("tunnel_peg", func(): return Kit.ellipsoid(Vector3(0.14, 0.06, 0.1))), B.team_plate(team), Vector3(0, 0.38, -1.25))
	return r
