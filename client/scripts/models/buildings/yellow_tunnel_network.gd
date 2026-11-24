## Tunnel Network (yellow ants; mutates runners): a wide crater riddled with
## tunnel holes, rimmed by raised ridges with yellow-glowing burrow lamps.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("TunnelNetwork", size, "ants")
	var b := r.body
	var glow_c: Color = B.GLOW.runner
	var sand := B.Mat.matte(Color(0.55, 0.42, 0.24), {"mottling": 0.35, "mottle_scale": 3.0, "pitting": 0.3, "pit_scale": 26.0})
	var crater := PackedVector2Array([Vector2(2.05, 0), Vector2(1.9, 0.35), Vector2(1.6, 0.55), Vector2(1.3, 0.35),
		Vector2(0.8, 0.12), Vector2(0.0, 0.08)])
	B.mound(b, "tunnel_crater", crater, sand, 0.2, 61)
	var holes := [Vector3(0, 0.12, 0), Vector3(0.75, 0.12, 0.35), Vector3(-0.7, 0.12, 0.45), Vector3(0.2, 0.12, -0.8),
		Vector3(-0.45, 0.12, -0.55)]
	for i in holes.size():
		var s := 1.0 if i == 0 else 0.6
		B.part(b, B.mesh("tunnel_hole", func(): return Kit.ellipsoid(Vector3(0.35, 0.03, 0.35))), B.hole(), holes[i],
				Basis.IDENTITY.scaled(Vector3.ONE * s))
		B.part(b, B.mesh("tunnel_hole_lip", func(): return B._ring_xz(0.37, 0.07)), sand, holes[i],
				Basis.IDENTITY.scaled(Vector3.ONE * s))
	for i in 4:
		var a := float(i) / 4 * TAU + 0.4
		B.gem(r, b, Vector3(cos(a) * 1.6, 0.6, sin(a) * 1.6), 0.12, B.glow(glow_c, 2.5), i)
	B.part(b, B.mesh("tunnel_ring", func(): return B._ring_xz(1.62, 0.06)), B.team_plate(team), Vector3(0, 0.55, 0))
	B.light(b, glow_c, 0.8, 3.0, Vector3(0, 1.0, 0))
	return r
