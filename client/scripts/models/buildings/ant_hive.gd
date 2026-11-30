## Hive (ant town hall: trains workers, main drop-off, +10 supply).
## Brief: the largest ant structure, a stepped dome mound in three tiers with
## a ring of six entrance holes at the base, a resin-glazed crown with team
## chitin plates, and amber light spilling from every entrance.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("AntHive", size, "ants")
	var b := r.body
	var glow := B.main_glow()
	# Three stacked tiers, each a wide dome set back from the one below.
	var tiers := [[2.05, 0.0, 0.95], [1.5, 0.8, 0.85], [0.95, 1.5, 0.75]]
	for i in tiers.size():
		var t: Array = tiers[i]
		var prof := PackedVector2Array([Vector2(t[0], 0), Vector2(t[0] * 0.97, t[2] * 0.4), Vector2(t[0] * 0.8, t[2] * 0.85),
			Vector2(t[0] * 0.55, t[2]), Vector2(0.0, t[2] * 1.02)])
		B.mound(b, "hive_tier_%d" % i, prof, B.soil(i == 1), 0.1, 7 + i, Vector3(0, t[1], 0))
	# Resin-glazed crown with team chitin plates around it.
	B.part(b, B.mesh("hive_crown", func(): return Kit.ellipsoid(Vector3(0.6, 0.4, 0.6), Callable(), 0.8, 14, 16)), B.resin(0.35),
			Vector3(0, 2.25, 0))
	for i in 6:
		var a := float(i) / 6 * TAU + 0.26
		B.part(b, B.mesh("hive_crown_plate", func(): return Kit.ellipsoid(Vector3(0.32, 0.05, 0.24), Callable(), 0.7, 8, 10)),
				B.team_plate(team), Vector3(cos(a) * 0.72, 2.2, sin(a) * 0.72), Basis(Vector3.UP, -a + PI * 0.5) * Basis(Vector3.RIGHT, -0.55))
	# Six entrances round the base, each lit from inside.
	for i in 6:
		var a := float(i) / 6 * TAU - PI * 0.5
		var at := Vector3(cos(a) * 2.0, 0.0, sin(a) * 2.0)
		var door_team: Variant = null  # only the main door carries the team colour
		if i == 0:
			door_team = team
		B.entrance(b, at, -a - PI * 0.5, 0.36, 0.42, door_team, B.soil(true))
		B.part(b, B.mesh("hive_door_glow", func(): return Kit.ellipsoid(Vector3(0.22, 0.2, 0.05))), B.glow(glow, 2.2),
				at * 0.97 + Vector3(0, 0.14, 0), Basis(Vector3.UP, -a - PI * 0.5))
	B.light(b, glow, 1.2, 4.5, Vector3(0, 0.6, -2.2))
	B.banner(r, b, Vector3(0.25, 2.55, 0.15), team, 1.0)
	B.pebbles(b, 2.1, 14, 11, B.Mat.matte(Color(0.5, 0.45, 0.4)))
	return r
