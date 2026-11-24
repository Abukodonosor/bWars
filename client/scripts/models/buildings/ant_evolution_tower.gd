## Evolution Tower (upgrades): a tall, twisted spire of packed soil and
## twigs, like a termite cathedral, crowned with a team-coloured beacon.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("EvolutionTower", size, "ants")
	var b := r.body
	B.mound(b, "tower_foot", PackedVector2Array([Vector2(1.5, 0), Vector2(1.2, 0.4), Vector2(0.7, 0.7), Vector2(0.0, 0.8)]),
			B.soil(true), 0.2, 33)
	B.spire(b, "ant_tower", 4.6, 0.85, B.soil(), 1.2, 9)
	# Buttress spires around the main one.
	for i in 3:
		var a := float(i) / 3 * TAU + 0.6
		var s := B.spire(b, "ant_tower_small", 2.2, 0.4, B.soil(), 1.6, 3)
		s.position = Vector3(cos(a) * 0.85, 0, sin(a) * 0.85)
	# Twig bracing spiralling up.
	for k in 6:
		var y := 0.8 + k * 0.6
		var a := k * 1.1
		var rr := 0.85 * (1.0 - y / 4.6 * 0.85) + 0.05
		B.part(b, B.mesh("tower_twig", func(): return Kit.limb(0.9, 0.035, 0.025, 1.0, 6)), B.wood(),
				Vector3(cos(a) * rr, y, sin(a) * rr), Basis(Vector3.UP, -a + PI * 0.5) * Basis(Vector3.BACK, 0.4))
	var beacon := B.gem(r, b, Vector3(0.0, 4.65, -0.1), 0.22, B.Mat.team_glow(team, 3.0))
	r.add_motion(beacon, "spin", 0.0, 0.8)
	B.light(b, team, 1.0, 3.0, Vector3(0, 4.7, 0))
	B.entrance(b, Vector3(0, 0, -0.95), 0.0, 0.3, 0.38, team, null)
	return r
