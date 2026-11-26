## Burrow Tunnel (tunnel pair): a low arched burrow mouth framed by two
## curved team-banded chitin ribs, the earth around rippled as if something
## long just slid in; faint green glow inside.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const C := preload("res://scripts/models/buildings/centipede_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := C.root("BurrowTunnel", size)
	var b := r.body
	var m := B.mound(b, "cent_tun_mound", PackedVector2Array([Vector2(1.7, 0), Vector2(1.4, 0.4), Vector2(0.8, 0.75), Vector2(0, 0.8)]), B.soil(true), 0.3, 23)
	m.scale = Vector3(1.0, 1.0, 0.8)
	B.entrance(b, Vector3(0, 0, -1.25), 0.0, 0.65, 0.65, null, C.mulch())
	for k in 2:
		C.arch(b, Vector3(0, 0, -1.2 + k * 0.35), 0.0, 0.8 - k * 0.1, 0.95 - k * 0.1, 0.13, 9, team, 2)
	# Ripples in the soil: low ridges behind the mouth.
	for k in 4:
		B.part(b, B.mesh("cent_tun_ripple_%d" % k, func(): return Kit.ellipsoid(Vector3(0.9 - k * 0.12, 0.08, 0.1))), B.soil(),
				Vector3(sin(k * 1.3) * 0.2, 0.7 - k * 0.12, 0.2 + k * 0.35))
	B.gem(r, b, Vector3(0, 0.3, -1.05), 0.12, B.glow(C.BIO, 1.6))
	B.light(b, C.BIO, 0.6, 2.5, Vector3(0, 0.5, -1.0))
	return r
