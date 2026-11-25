## Silk Tunnel (spider utility: a tunnel pair for moving ambushers).
## Brief: a small burrow mouth under a tented silk dome collar held up by
## three bone pegs, teal glow inside.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("SilkTunnel", size, "spiders")
	var b := r.body
	var teal: Color = B.SILK_TEAL
	B.mound(b, "silk_tunnel_lip", PackedVector2Array([Vector2(1.4, 0), Vector2(1.2, 0.2), Vector2(0.95, 0.25), Vector2(0.85, 0.1)]),
			B.basalt(), 0.2, 91)
	B.part(b, B.mesh("silk_tunnel_hole", func(): return Kit.ellipsoid(Vector3(0.88, 0.03, 0.88))), B.hole(), Vector3(0, 0.08, 0))
	B.part(b, B.mesh("silk_tunnel_glow", func(): return Kit.ellipsoid(Vector3(0.45, 0.02, 0.45))), B.glow(teal, 1.2), Vector3(0, 0.1, 0))
	# Tented silk dome held up by three bone pegs.
	var apex := Vector3(0, 1.5, 0)
	for i in 3:
		var a := float(i) / 3 * TAU + 0.5
		var foot := Vector3(cos(a) * 1.25, 0, sin(a) * 1.25)
		B.part(b, B.mesh("silk_tunnel_peg_%d" % i, func(): return Kit.tube(PackedVector3Array([foot, foot.lerp(apex, 0.5) + Vector3(0, 0.1, 0), apex]),
				PackedFloat32Array([0.07, 0.05, 0.03]), 6)), B.bone(), Vector3.ZERO)
	var tent := B.part(b, B.mesh("silk_tunnel_tent", func(): return B.web_sheet(0.05, 1.45, 1.3, 0.25, 6)), B.silk_sheet(), Vector3.ZERO)
	tent.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	B.part(b, B.mesh("silk_tunnel_banner", func(): return Kit.ellipsoid(Vector3(0.12, 0.25, 0.03))), B.team_silk(team),
			apex + Vector3(0, -0.35, 0.05))
	B.light(b, teal, 0.6, 2.5, Vector3(0, 0.5, 0))
	return r
