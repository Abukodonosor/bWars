## Ember Nest (red ants' ranged mutation: Worker -> Fire Spitter; replaces
## the Venom Nest). Brief: a cracked kiln-like cone of scorched clay with
## ember fissures and a thin smoke plume; same height as the Venom Nest but
## a wide charred cone, not a dripping stack.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("EmberNest", size, "ants")
	var b := r.body
	var ember: Color = B.EMBER
	var clay := B.Mat.matte(Color(0.28, 0.12, 0.07), {"mottling": 0.55, "mottle_scale": 4.0, "pitting": 0.35, "pit_scale": 20.0,
		"emission_color": ember, "fresnel_glow": 0.15})
	var cone := PackedVector2Array([Vector2(1.95, 0), Vector2(1.6, 0.5), Vector2(1.05, 1.6), Vector2(0.62, 2.7),
		Vector2(0.55, 3.0), Vector2(0.38, 2.92), Vector2(0.0, 2.6)])
	B.mound(b, "ember_cone", cone, clay, 0.12, 57)
	# Ember fissures: glowing cracks zig-zagging down the cone.
	for a in [0.2, 1.4, 2.6, 3.9, 5.1]:
		var pts := PackedVector3Array()
		var rs := PackedFloat32Array()
		for k in 7:
			var y := 2.7 - k * 0.42
			var rr := B.lathe_radius(cone, maxf(y, 0.05)) + 0.015
			var aa: float = a + (0.08 if k % 2 == 0 else -0.08)
			pts.append(Vector3(cos(aa) * rr, y, sin(aa) * rr))
			rs.append(0.035)
		B.part(b, B.mesh("ember_crack_%s" % a, func(): return Kit.tube(pts, rs, 4, 0.9)), B.glow(ember, 2.6), Vector3.ZERO)
	B.part(b, B.mesh("ember_crater", func(): return Kit.ellipsoid(Vector3(0.4, 0.08, 0.4))), B.glow(ember, 4.5), Vector3(0, 2.95, 0))
	# Thin smoke plume: soft dark puffs drifting up.
	var smoke := B.Mat.matte(Color(0.2, 0.18, 0.17), {"roughness": 1.0, "rim": 0.0, "translucency": 0.5})
	for i in 4:
		var puff := B.part(b, B.mesh("ember_puff", func(): return Kit.ellipsoid(Vector3.ONE * 0.18, Callable(), 0.9, 8, 10)), smoke,
				Vector3(0.05 * i, 3.25 + i * 0.32, 0.04 * i), Basis.IDENTITY.scaled(Vector3.ONE * (1.0 + i * 0.35)))
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		r.add_motion(puff, "bob", 0.08, 0.6 + i * 0.2, i)
	B.part(b, B.mesh("ember_band", func(): return B._ring_xz(1.3, 0.08)), B.team_plate(team), Vector3(0, 1.0, 0))
	B.light(b, ember, 1.5, 4.0, Vector3(0, 3.2, 0))
	B.entrance(b, Vector3(0, 0, -1.85), 0.0, 0.4, 0.42, team, clay)
	return r
