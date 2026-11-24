## Ant Hive (townhall, drop-off, trains workers): the biggest ant mound,
## thatched with needles, ringed by entrances, chitin ribs and a team banner.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("AntHive", size, "ants")
	var b := r.body
	var profile := PackedVector2Array([Vector2(2.05, 0), Vector2(1.98, 0.3), Vector2(1.7, 0.9),
		Vector2(1.25, 1.5), Vector2(0.75, 1.95), Vector2(0.5, 2.15), Vector2(0.42, 2.3),
		Vector2(0.3, 2.28), Vector2(0.0, 2.1)])
	B.mound(b, "hive", profile, B.soil())
	B.thatch(b, "hive", profile, 420, 17, 2.1)
	# Side mounds break the cone into a colony silhouette.
	var side := PackedVector2Array([Vector2(0.95, 0), Vector2(0.85, 0.35), Vector2(0.55, 0.75),
		Vector2(0.25, 0.95), Vector2(0.0, 1.0)])
	for p in [[Vector3(1.35, 0, 0.7), 1.0], [Vector3(-1.25, 0, 0.95), 0.8], [Vector3(-0.3, 0, 1.5), 0.7]]:
		B.mound(b, "hive_side", side, B.soil(), 0.2, 3, p[0]).scale = Vector3.ONE * p[1]
	# Chitin ribs arching up the flanks: salvaged carapace as structure.
	var chitin := B.chitin(team)
	for a in [0.75, 2.35, 3.9, 5.5]:
		B.part(b, B.mesh("hive_rib", func(): return B.rib(profile, 1.8)), chitin, Vector3.ZERO, Basis(Vector3.UP, a))
	# Main gate with team arch and tusks, plus side entrances.
	var front := Vector3(0, 0, -2.2)
	B.entrance(b, front, 0.0, 0.56, 0.62, team, B.soil(true))
	for sx in [-1.0, 1.0]:
		B.horn(b, front + Vector3(sx * 0.85, 0.16, 0.05), sx * 0.25, 1.25, 0.16, chitin, sx)
	for a in [1.1, 2.6, 4.0, 5.2]:
		var y := 0.35 + fmod(a * 0.37, 0.5)
		var rr := B.lathe_radius(profile, y) + 0.01
		var hole := B.part(b, B.mesh("hive_side_hole", func(): return Kit.ellipsoid(Vector3(0.16, 0.12, 0.05),
				Callable(), 1.0, 8, 10)), B.hole(), Vector3(cos(a) * rr, y, sin(a) * rr))
		hole.basis = Basis.looking_at(Vector3(cos(a), 0.15, sin(a)))
	B.part(b, B.mesh("hive_top_hole", func(): return Kit.ellipsoid(Vector3(0.3, 0.1, 0.3))), B.hole(), Vector3(0, 2.25, 0))
	# Amber resin nodules glowing in the team colour.
	var gem := B.Mat.team_glow(team, 1.6)
	for i in 6:
		var a: float = [0.6, 2.1, 3.3, 4.4, 5.5, 1.4][i]
		var y: float = [1.2, 0.7, 1.5, 0.5, 1.1, 1.75][i]
		var rr := B.lathe_radius(profile, y) + 0.02
		B.gem(r, b, Vector3(cos(a) * rr, y, sin(a) * rr), 0.13, gem, i * 1.3, Vector3(cos(a), 0.2, sin(a)))
	B.banner(r, b, Vector3(0.25, 2.1, 0.15), team)
	B.pebbles(b, 2.0, 14, 11, B.Mat.matte(Color(0.5, 0.45, 0.4)))
	return r
