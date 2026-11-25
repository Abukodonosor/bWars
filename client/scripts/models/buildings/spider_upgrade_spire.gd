## Evolution Spire (spider_upgrade_spire; the tier-2 gate, research).
## Brief: the tallest spider structure, a thin black needle spire with silk
## spiralling up it and a violet crystal hanging from a thread at the top,
## pulsing slowly. Angular and wrapped, never confused with the ant spire.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("SpiderEvolutionSpire", size, "spiders")
	var b := r.body
	var violet: Color = B.VIOLET
	B.mound(b, "sspire_foot", PackedVector2Array([Vector2(1.3, 0), Vector2(1.0, 0.25), Vector2(0.0, 0.35)]), B.basalt(), 0.25, 3)
	B.spire(b, "spider_needle", 6.0, 0.45, B.basalt(), 0.2, 13)
	var pts := PackedVector3Array()
	var rs := PackedFloat32Array()
	for i in 49:
		var t := float(i) / 48
		var rr := 0.45 * (1.0 - t * 0.85) + 0.04
		pts.append(Vector3(cos(t * TAU * 4.0) * rr, 0.2 + t * 5.4, sin(t * TAU * 4.0) * rr - 0.08))
		rs.append(0.04)
	B.part(b, B.mesh("sspire_spiral", func(): return Kit.tube(pts, rs, 5, 0.9, false, false)), B.silk(), Vector3.ZERO)
	# Gallows arm at the top, the crystal hanging from a thread.
	var arm_end := Vector3(0.6, 5.7, -0.08)
	B.part(b, B.mesh("sspire_arm", func(): return Kit.tube(PackedVector3Array([Vector3(0, 5.8, -0.08), arm_end]), PackedFloat32Array([0.05, 0.03]), 5)),
			B.bone(), Vector3.ZERO)
	var pend := Node3D.new()
	pend.position = arm_end
	b.add_child(pend)
	B.part(pend, B.mesh("sspire_thread", func(): return Kit.tube(PackedVector3Array([Vector3.ZERO, Vector3(0, -0.6, 0)]), PackedFloat32Array([0.01, 0.01]), 3, 0.95, false, false)),
			B.silk(), Vector3.ZERO)
	var crystal := B.part(pend, B.mesh("sspire_crystal", func(): return Kit.crystal(0.16, 0.55, 6)), B.glow(violet, 3.0), Vector3(0, -1.15, 0))
	r.add_motion(pend, "sway", 0.08, 0.9)
	r.add_motion(crystal, "pulse", 0.1, 1.2)
	B.part(b, B.mesh("sspire_banner", func(): return Kit.ellipsoid(Vector3(0.14, 0.4, 0.03))), B.team_silk(team), Vector3(0, 1.2, -0.58))
	B.light(b, violet, 1.1, 3.5, Vector3(0.6, 4.8, 0))
	return r
