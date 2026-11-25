## Venom Den (mutation, tier-2 ranged poison: Spiderling -> Widow).
## Brief: a hunched dark-rock den with swollen venom sacs on its roof that
## drip into a basin at the door, venom-green glow from the sacs.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("VenomDen", size, "spiders")
	var b := r.body
	var venom: Color = B.VENOM
	var den := PackedVector2Array([Vector2(1.85, 0), Vector2(1.8, 0.5), Vector2(1.5, 1.1), Vector2(0.95, 1.45), Vector2(0.0, 1.5)])
	var shell := B.mound(b, "den_rock", den, B.basalt(), 0.3, 15)
	shell.scale = Vector3(1.0, 1.0, 0.85)
	B.entrance(b, Vector3(0, 0, -1.6), 0.0, 0.5, 0.6, null, B.basalt())
	var sac := B.sac(venom, Color(0.25, 0.4, 0.12), 0.7)
	for s in [[Vector3(0.0, 1.55, 0.1), 0.42], [Vector3(-0.65, 1.3, 0.25), 0.3], [Vector3(0.6, 1.32, 0.3), 0.32], [Vector3(0.25, 1.4, -0.45), 0.26]]:
		var m := B.part(b, B.mesh("den_sac_%s" % s[1], func(): return Kit.ellipsoid(Vector3(s[1], s[1] * 1.15, s[1]),
				func(t: float) -> float: return 0.7 + 0.3 * sin(t * PI), 0.7, 12, 14)), sac, s[0])
		r.add_motion(m, "pulse", 0.05, 1.3, s[1] * 10.0)
	# Drips running from the front sac down to the basin at the door.
	B.part(b, B.mesh("den_drip", func(): return Kit.tube(PackedVector3Array([Vector3(0.2, 1.3, -0.55), Vector3(0.25, 0.8, -1.25),
			Vector3(0.3, 0.12, -1.85)]), PackedFloat32Array([0.05, 0.035, 0.02]), 5)), B.glow(venom, 1.8), Vector3.ZERO)
	B.part(b, B.mesh("den_basin", func(): return Kit.lathe(PackedVector2Array([Vector2(0.55, 0), Vector2(0.55, 0.2), Vector2(0.45, 0.22),
			Vector2(0.0, 0.12)]), 12, 0.05, 2)), B.basalt(), Vector3(0.3, 0, -2.0))
	B.part(b, B.mesh("den_pool", func(): return Kit.ellipsoid(Vector3(0.44, 0.03, 0.44))), B.glow(venom, 1.8), Vector3(0.3, 0.17, -2.0))
	B.part(b, B.mesh("den_banner", func(): return Kit.ellipsoid(Vector3(0.16, 0.4, 0.03))), B.team_silk(team), Vector3(-0.7, 0.6, -1.45))
	B.light(b, venom, 1.0, 3.5, Vector3(0, 2.0, 0))
	return r
