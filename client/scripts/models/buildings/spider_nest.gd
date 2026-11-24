## Spider Nest (townhall, drop-off, hatches spiderlings): a stone outcrop
## with a tall silk funnel, a draped sheet web, guy-lines, team-tipped fang
## spikes, glowing eyes in the rock and a clutch of egg sacs.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("SpiderNest", size, "spiders")
	var b := r.body
	var stone := B.stone()
	var silk := B.silk()
	var rock := PackedVector2Array([Vector2(2.0, 0), Vector2(1.9, 0.35), Vector2(1.55, 0.8),
		Vector2(1.0, 1.05), Vector2(0.0, 1.1)])
	B.mound(b, "nest_rock", rock, stone, 0.28, 5, Vector3.ZERO, 22)
	var funnel := PackedVector2Array([Vector2(1.15, 0.85), Vector2(1.0, 1.35), Vector2(0.72, 1.95),
		Vector2(0.55, 2.45), Vector2(0.62, 2.7), Vector2(0.75, 2.8), Vector2(0.45, 2.72), Vector2(0.3, 2.4)])
	B.part(b, B.mesh("nest_funnel", func(): return Kit.lathe(funnel, 22, 0.1, 9, 0.75)), silk, Vector3(0.1, 0, 0.25))
	B.part(b, B.mesh("nest_mouth", func(): return Kit.ellipsoid(Vector3(0.42, 0.06, 0.42))), B.hole(), Vector3(0.1, 2.62, 0.25))
	var sheet := B.part(b, B.mesh("nest_sheet", func(): return B.web_sheet(0.62, 2.35, 2.25, 0.05, 14)), B.silk_sheet(),
			Vector3(0.1, 0, 0.25))
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in 7:
		var a := float(i) / 7 * TAU + 0.3
		B.strand(b, Vector3(0.1 + cos(a) * 0.62, 2.35, 0.25 + sin(a) * 0.62), Vector3(cos(a) * 2.25, 0.02, sin(a) * 2.25), 0.25, 0.022)
	var chitin := B.chitin(team, true)
	for i in 5:
		var a := float(i) / 5 * TAU + 0.9
		var spike := B.horn(b, Vector3(cos(a) * 1.55, 0.2, sin(a) * 1.55), -a + PI * 0.5, 1.1, 0.15, chitin)
		B.part(spike, B.mesh("nest_spike_tip", func(): return Kit.ellipsoid(Vector3.ONE * 0.09)), B.team_plate(team),
				Vector3(0, 0.05, 0))
	var egg_m := B.Mat.glow(B.SILK, 0.15, {"base_color": B.SILK, "team_glow": "emission", "team_color": team,
			"emission_color": team, "fresnel_glow": 1.2, "roughness": 0.6, "clearcoat": 0.0, "translucency": 0.8})
	var eggs := [[Vector3(-0.85, 0.72, -0.85), 0.34], [Vector3(-0.4, 0.75, -1.05), 0.27],
		[Vector3(-1.15, 0.6, -0.35), 0.26], [Vector3(0.95, 0.7, -0.75), 0.3]]
	for i in eggs.size():
		var rr: float = eggs[i][1]
		var e := B.part(b, B.mesh("egg_%s" % rr, func(): return Kit.ellipsoid(Vector3(rr, rr * 1.15, rr), Callable(), 0.7)),
				egg_m, eggs[i][0] + Vector3(0, rr * 0.95, 0))
		r.add_motion(e, "pulse", 0.04, 1.6, i * 1.1)
	for e in [[-0.13, 0.42, 0.13], [0.13, 0.42, 0.13], [-0.32, 0.35, 0.09], [0.32, 0.35, 0.09]]:
		var a: float = -PI * 0.5 + e[0] * 0.9
		var rr := B.lathe_radius(rock, e[1]) * 0.98
		B.part(b, B.mesh("nest_eye_%s" % e[2], func(): return Kit.ellipsoid(Vector3.ONE * e[2], Callable(), 1.0, 6, 8)),
				B.Mat.team_glow(team, 3.0), Vector3(cos(a) * rr, e[1], sin(a) * rr))
	B.pebbles(b, 2.1, 10, 4, stone)
	return r
