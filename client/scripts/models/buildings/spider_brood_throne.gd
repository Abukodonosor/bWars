## Brood Throne (mutation, capital tier 3: Spiderling -> Giant Tarantula).
## Brief: a massive rock throne flanked by arching leg-like spires, giant egg
## sacs heaped at its base, strong violet glow from the egg sacs. The widest
## spider building after the Nest.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("BroodThrone", size, "spiders")
	var b := r.body
	var violet: Color = B.VIOLET
	for k in 3:
		var w := 2.05 - k * 0.45
		B.part(b, B.mesh("throne_tier_%d" % k, func(): return Kit.lathe(PackedVector2Array([Vector2(w, 0), Vector2(w * 0.95, 0.45),
				Vector2(w * 0.85, 0.5), Vector2(0.0, 0.5)]), 7, 0.12, k + 3)), B.basalt(), Vector3(0, k * 0.48, 0.15 * k))
	# Throne back.
	B.part(b, B.mesh("throne_back", func(): return Kit.ellipsoid(Vector3(0.9, 1.1, 0.25), Callable(), 0.6, 12, 12)), B.basalt(),
			Vector3(0, 2.2, 0.75))
	# Leg-like spires arching over the seat from both sides.
	for sx in [-1.0, 1.0]:
		for k in 2:
			var base := Vector3(sx * (1.4 + k * 0.35), 0.4, 0.4 - k * 0.6)
			var path := Kit.smooth_path(PackedVector3Array([base, base + Vector3(sx * 0.3, 1.5, 0), base + Vector3(-sx * 0.4, 2.6, 0.1),
					base + Vector3(-sx * 1.0, 2.3, 0.1)]), PackedFloat32Array([0.16, 0.12, 0.08, 0.01]), 4)
			B.part(b, B.mesh("throne_leg_%s_%d" % [sx, k], func(): return Kit.tube(path[0], path[1], 7, 0.6, false, true)), B.bone(), Vector3.ZERO)
	var eggs := B.sac(violet, Color(0.85, 0.78, 0.9), 0.9)
	for e in [[Vector3(0, 0.45, -1.6), 0.42], [Vector3(-0.65, 0.38, -1.4), 0.34], [Vector3(0.62, 0.38, -1.45), 0.36],
			[Vector3(-0.3, 0.75, -1.25), 0.28], [Vector3(0.3, 0.78, -1.2), 0.27]]:
		var m := B.part(b, B.mesh("throne_egg_%s" % e[1], func(): return Kit.ellipsoid(Vector3.ONE * e[1], Callable(), 0.8, 12, 14)), eggs, e[0])
		r.add_motion(m, "pulse", 0.04, 1.1, e[1] * 9.0)
	B.part(b, B.mesh("throne_band", func(): return B._ring_xz(1.5, 0.07)), B.team_silk(team), Vector3(0, 0.95, 0.15))
	B.light(b, violet, 1.4, 4.0, Vector3(0, 1.0, -1.6))
	return r
