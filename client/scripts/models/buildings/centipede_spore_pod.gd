## Spore Pod (defence tower): a bulbous puffball fungus on a short segmented
## stalk, its top split open like a mouth; pale gold glow and spore haze.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const C := preload("res://scripts/models/buildings/centipede_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := C.root("SporePod", size)
	var b := r.body
	B.mound(b, "cent_pod_base", PackedVector2Array([Vector2(1.3, 0), Vector2(1.0, 0.2), Vector2(0.4, 0.3), Vector2(0, 0.3)]), C.mulch(), 0.25, 8)
	for i in 3:
		B.part(b, B.mesh("cent_pod_seg", func(): return Kit.ellipsoid(Vector3(0.42, 0.28, 0.42), Callable(), 0.6, 8, 12)),
				C.band(team) if i == 1 else C.ring(), Vector3(0, 0.35 + i * 0.42, 0))
	var ball := B.part(b, B.mesh("cent_pod_ball", func(): return Kit.lathe(PackedVector2Array([Vector2(0.3, 0), Vector2(0.95, 0.4),
			Vector2(1.05, 0.95), Vector2(0.8, 1.45), Vector2(0.45, 1.6), Vector2(0.35, 1.45)]), 18, 0.08, 6)), C.fungus(C.SPORE), Vector3(0, 1.3, 0))
	r.add_motion(ball, "pulse", 0.03, 0.9)
	B.part(b, B.mesh("cent_pod_mouth", func(): return Kit.ellipsoid(Vector3(0.4, 0.06, 0.4))), B.glow(C.SPORE, 2.0), Vector3(0, 2.82, 0))
	for k in 5:
		var puff := B.gem(r, b, Vector3(sin(k * 1.3) * 0.35, 3.0 + k * 0.18, cos(k * 1.3) * 0.35), 0.08, B.glow(C.SPORE, 1.2), k)
		r.add_motion(puff, "bob", 0.15, 0.6, k)
	B.light(b, C.SPORE, 1.0, 3.5, Vector3(0, 3.0, 0))
	return r
