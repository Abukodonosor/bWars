## Matriarch Shrine (summons the matriarch hero): a ring of standing fang
## stones around a silk-wrapped idol, linked by strands, violet glow.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("SpiderShrine", size, "spiders")
	var b := r.body
	var glow_c: Color = B.GLOW.shrine
	var stone := B.stone()
	var tops := []
	for i in 6:
		var a := float(i) / 6 * TAU
		var h := 1.5 + 0.3 * (i % 2)
		B.horn(b, Vector3(cos(a) * 1.55, 0, sin(a) * 1.55), -a + PI * 0.5, h, 0.22, stone)
		tops.append(Vector3(cos(a) * 1.45, h * 0.9, sin(a) * 1.45))
	for i in 6:
		B.strand(b, tops[i], tops[(i + 1) % 6], 0.2, 0.016)
	var idol := B.cocoon(b, Vector3(0, 1.1, 0), 0.4, 0.95, B.silk())
	idol.name = "Idol"
	var orb := B.gem(r, b, Vector3(0, 2.35, 0), 0.25, B.glow(glow_c, 2.5))
	r.add_motion(orb, "bob", 0.08, 1.0)
	B.part(b, B.mesh("shrine_disc", func(): return Kit.lathe(PackedVector2Array([Vector2(1.9, 0), Vector2(1.8, 0.12),
			Vector2(0.0, 0.14)]), 6, 0.05, 1)), stone, Vector3.ZERO)
	B.part(b, B.mesh("shrine_ring", func(): return B._ring_xz(1.0, 0.06)), B.team_plate(team), Vector3(0, 0.16, 0))
	B.light(b, glow_c, 1.0, 3.5, Vector3(0, 2.0, 0))
	return r
