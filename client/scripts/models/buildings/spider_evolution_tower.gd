## Evolution Tower (spider upgrades): a tall stone needle wrapped in a
## spiral of silk, with web flags strung from it and a team beacon on top.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("SpiderEvolutionTower", size, "spiders")
	var b := r.body
	B.mound(b, "stower_foot", PackedVector2Array([Vector2(1.5, 0), Vector2(1.2, 0.3), Vector2(0.0, 0.4)]), B.stone(), 0.25, 3)
	B.spire(b, "spider_tower", 4.8, 0.75, B.stone(), 0.6, 13)
	# Silk spiral up the needle.
	var pts := PackedVector3Array()
	var rs := PackedFloat32Array()
	for i in 41:
		var t := float(i) / 40
		var rr := 0.75 * (1.0 - t * 0.85) + 0.04
		pts.append(Vector3(cos(t * TAU * 3.0) * rr, t * 4.5, sin(t * TAU * 3.0) * rr - 0.13))
		rs.append(0.05)
	B.part(b, B.mesh("stower_spiral", func(): return Kit.tube(pts, rs, 5, 0.9, false, false)), B.silk(), Vector3.ZERO)
	for i in 4:
		var a := float(i) / 4 * TAU + 0.3
		B.strand(b, Vector3(0, 3.6, -0.1), Vector3(cos(a) * 1.9, 0.02, sin(a) * 1.9), 0.3, 0.018)
	var beacon := B.gem(r, b, Vector3(0, 4.85, -0.13), 0.22, B.Mat.team_glow(team, 3.0))
	r.add_motion(beacon, "spin", 0.0, 0.8)
	B.light(b, team, 1.0, 3.0, Vector3(0, 4.9, 0))
	return r
