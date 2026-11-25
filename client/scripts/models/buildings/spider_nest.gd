## Nest (spider town hall: trains spiderlings, main drop-off, +10 supply).
## Brief: the largest spider structure, a tall inverted funnel web anchored
## on four dark basalt pillars, layered silk sheets and guy-lines to the
## ground, violet glow deep in the funnel throat, team silk banners on the
## pillars.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("SpiderNest", size, "spiders")
	var b := r.body
	var violet: Color = B.VIOLET
	# Four basalt pillars, leaning slightly outward, team banners hanging.
	var tops := []
	for i in 4:
		var a := float(i) / 4 * TAU + PI * 0.25
		var foot := Vector3(cos(a) * 1.65, 0, sin(a) * 1.65)
		var top := Vector3(cos(a) * 1.8, 2.9, sin(a) * 1.8)
		B.part(b, B.mesh("nest_pillar_%d" % i, func(): return Kit.tube(PackedVector3Array([foot, foot.lerp(top, 0.5) + Vector3(0, 0, 0), top]),
				PackedFloat32Array([0.28, 0.2, 0.14]), 7, 0.6, false, true)), B.basalt(), Vector3.ZERO)
		tops.append(top)
		var banner := B.part(b, B.mesh("nest_banner", func(): return Kit.ellipsoid(Vector3(0.18, 0.5, 0.03), Callable(), 0.9, 6, 10)),
				B.team_silk(team), top.lerp(foot, 0.25) + Vector3(cos(a), 0, sin(a)) * 0.22, Basis(Vector3.UP, -a + PI * 0.5))
		r.add_motion(banner, "sway", 0.06, 1.1, i)
	# Inverted funnel: wide mouth at the top, throat narrowing to the ground.
	var funnel := PackedVector2Array([Vector2(0.35, 0.2), Vector2(0.45, 0.9), Vector2(0.75, 1.7), Vector2(1.2, 2.4),
		Vector2(1.55, 2.85), Vector2(1.5, 2.9)])
	B.part(b, B.mesh("nest_funnel", func(): return Kit.lathe(funnel, 24, 0.08, 9, 0.75)), B.silk(), Vector3.ZERO)
	B.part(b, B.mesh("nest_throat", func(): return Kit.ellipsoid(Vector3(0.38, 0.05, 0.38))), B.glow(violet, 3.0), Vector3(0, 0.25, 0))
	# Layered silk sheets from the funnel lip out to the pillar tops and ground.
	for k in 2:
		var sheet := B.part(b, B.mesh("nest_sheet_%d" % k, func(): return B.web_sheet(1.2 + k * 0.3, 2.6 - k * 0.9, 2.3, 0.05, 12)),
				B.silk_sheet(), Vector3.ZERO, Basis(Vector3.UP, k * 0.3))
		sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in 4:
		B.strand(b, tops[i], tops[(i + 1) % 4], 0.3, 0.025)
		B.strand(b, tops[i], (tops[i] as Vector3) * Vector3(1.3, 0, 1.3) + Vector3(0, 0.02, 0), 0.2, 0.02)
	B.light(b, violet, 1.2, 4.0, Vector3(0, 0.8, 0))
	return r
