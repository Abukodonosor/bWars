## Molting Pit (mutation: Redhead, Stone Centipede): a deep round pit lined
## with shed centipede skins hanging from a ring of chitin hooks, a coiled
## cast skin on the rim, orange-red glow from the bottom.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const C := preload("res://scripts/models/buildings/centipede_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := C.root("MoltingPit", size)
	var b := r.body
	B.part(b, B.mesh("cent_molt_rim", func(): return Kit.lathe(PackedVector2Array([Vector2(1.85, 0), Vector2(1.6, 0.55), Vector2(1.2, 0.6),
			Vector2(1.05, 0.2), Vector2(0, 0.05)]), 24, 0.18, 9)), B.basalt(), Vector3.ZERO)
	B.part(b, B.mesh("cent_molt_glow", func(): return Kit.ellipsoid(Vector3(1.0, 0.05, 1.0))), B.glow(C.VENOM, 1.8), Vector3(0, 0.12, 0))
	for i in 6:
		var a := float(i) / 6.0 * TAU + 0.3
		var at := Vector3(cos(a) * 1.35, 0.5, sin(a) * 1.35)
		B.horn(b, at, -a + PI, 1.1, 0.07, C.band(team) if i % 2 == 0 else C.ring(), 1.0)
		C.husk(b, at + Vector3(-cos(a) * 0.15, 0.25, -sin(a) * 0.15), -a, 0.7, PI * 0.5)
	C.husk(b, Vector3(1.2, 0.62, -0.9), 0.8, 1.1)
	C.husk(b, Vector3(1.0, 0.62, -1.2), 2.2, 0.8)
	B.light(b, C.VENOM, 1.4, 3.5, Vector3(0, 0.4, 0))
	return r
