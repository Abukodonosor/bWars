## Matriarch Shrine (utility: trains and revives the Matriarch hero).
## Brief: eight black obsidian standing stones leaning inward like spider
## legs around a central altar web, violet glow at the centre. Ritual and
## radial.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("SpiderShrine", size, "spiders")
	var b := r.body
	var violet: Color = B.VIOLET
	var obsidian := B.Mat.chitin(Color(0.04, 0.035, 0.05), Color.WHITE, 0.0, {"roughness": 0.08, "clearcoat": 1.0,
		"clearcoat_roughness": 0.02, "specular": 0.9, "rim": 0.3, "mottling": 0.05})
	for i in 8:
		var a := float(i) / 8 * TAU
		var foot := Vector3(cos(a) * 1.75, 0, sin(a) * 1.75)
		# Bent like a spider leg: up and out, then leaning in over the altar.
		var path := Kit.smooth_path(PackedVector3Array([foot, foot * 1.05 + Vector3(0, 1.3, 0), foot * 0.75 + Vector3(0, 2.2, 0),
				foot * 0.35 + Vector3(0, 2.0, 0)]), PackedFloat32Array([0.22, 0.17, 0.11, 0.02]), 4)
		B.part(b, B.mesh("shrine_stone_%d" % i, func(): return Kit.tube(path[0], path[1], 6, 0.6, false, true)), obsidian, Vector3.ZERO)
	B.part(b, B.mesh("shrine_disc", func(): return Kit.lathe(PackedVector2Array([Vector2(1.95, 0), Vector2(1.85, 0.12),
			Vector2(0.0, 0.14)]), 8, 0.05, 1)), B.basalt(), Vector3.ZERO)
	B.part(b, B.mesh("shrine_altar", func(): return Kit.lathe(PackedVector2Array([Vector2(0.5, 0), Vector2(0.4, 0.45), Vector2(0.5, 0.55),
			Vector2(0.0, 0.55)]), 8, 0.0, 2)), B.basalt(), Vector3(0, 0.12, 0))
	var web := B.orb_web(b, Vector3(0, 0.72, 0), 0.9)
	web.basis = Basis(Vector3.RIGHT, -PI * 0.5)
	var orb := B.gem(r, b, Vector3(0, 1.1, 0), 0.24, B.glow(violet, 3.0))
	r.add_motion(orb, "bob", 0.08, 1.0)
	B.part(b, B.mesh("shrine_ring", func(): return B._ring_xz(1.0, 0.05)), B.team_silk(team), Vector3(0, 0.16, 0))
	B.light(b, violet, 1.2, 3.5, Vector3(0, 1.3, 0))
	return r
