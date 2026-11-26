## Spitter Mound (defense: a stationary acid tower, range 6, hits air).
## Brief: a compact round mound with a crenellated rim and three spout holes
## facing outward, spitter heads peeking out, acid-green glow in the holes.
## Small footprint (radius 1.5).
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("SpitterMound", size, "ants")
	var b := r.body
	var acid := Color(0.55, 0.95, 0.2)
	var prof := PackedVector2Array([Vector2(1.9, 0), Vector2(1.8, 0.6), Vector2(1.55, 1.3), Vector2(1.45, 1.6), Vector2(0.0, 1.55)])
	B.mound(b, "spit_mound", prof, B.soil(), 0.1, 77)
	# Crenellated rim: merlons around the top.
	for i in 10:
		var a := float(i) / 10 * TAU
		B.part(b, B.mesh("spit_merlon", func(): return Kit.ellipsoid(Vector3(0.22, 0.24, 0.18), Callable(), 0.7, 8, 10)),
				B.team_plate(team) if i % 2 == 0 else B.soil(true), Vector3(cos(a) * 1.45, 1.7, sin(a) * 1.45), Basis(Vector3.UP, -a))
	var head_m := B.chitin(team)
	for i in 3:
		var a := float(i) / 3 * TAU - PI * 0.5
		var out := Vector3(cos(a), 0, sin(a))
		var at := out * 1.72 + Vector3(0, 0.75, 0)
		B.part(b, B.mesh("spit_hole", func(): return Kit.ellipsoid(Vector3(0.3, 0.3, 0.08))), B.glow(acid, 2.5), at, Basis.looking_at(out))
		# A spitter's head peeking out of each hole.
		var head := B.part(b, B.mesh("spit_head", func(): return Kit.ellipsoid(Vector3(0.18, 0.15, 0.2), Callable(), 0.6, 10, 12)), head_m,
				at + out * 0.05 + Vector3(0, -0.02, 0))
		r.add_motion(head, "bob", 0.04, 1.4, i * 2.0)
	B.light(b, acid, 0.7, 3.0, Vector3(0, 1.0, -1.9))
	return r
