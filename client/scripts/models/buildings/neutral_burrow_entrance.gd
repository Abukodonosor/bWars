## Burrow Entrance (neutral map tunnel): a low rocky ring around a dark
## shaft braced with old roots. No team colour: it belongs to nobody.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(_team: Color, radius := 1.5) -> Node3D:
	var r := B.root("Burrow", 1.0, "neutral")
	var b := r.body
	var stone := B.Mat.matte(B.STONE.darkened(0.15), {"mottle_scale": 2.0, "mottling": 0.35, "pitting": 0.3, "pit_scale": 22.0})
	var lip := PackedVector2Array([Vector2(radius, 0), Vector2(radius * 0.95, 0.25),
		Vector2(radius * 0.75, 0.5), Vector2(radius * 0.55, 0.45), Vector2(radius * 0.5, 0.2)])
	B.part(b, B.mesh("burrow_lip_%s" % radius, func(): return Kit.lathe(lip, 22, 0.22, 21)), B.soil(true), Vector3.ZERO)
	B.part(b, B.mesh("burrow_shaft_%s" % radius, func(): return Kit.ellipsoid(
			Vector3(radius * 0.56, 0.02, radius * 0.56), Callable(), 1.0)), B.hole(), Vector3(0, 0.12, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 7:
		var a := float(i) / 7 * TAU + rng.randf() * 0.4
		var rr := rng.randf_range(0.18, 0.32) * radius / 1.5
		B.part(b, B.mesh("pebble", func(): return Kit.ellipsoid(Vector3(1, 0.6, 0.85), Callable(), 0.6, 6, 8)), stone,
				Vector3(cos(a), 0, sin(a)) * radius * 0.78 + Vector3(0, rr * 0.55, 0),
				Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rr))
	# Old roots arching over the shaft.
	for a in [0.5, 2.6]:
		B.part(b, B.mesh("burrow_root_%s" % radius, func(): return B._arch(radius * 0.6, 0.45, 0.06)), B.wood(),
				Vector3(0, 0.1, 0), Basis(Vector3.UP, a))
	return r
