## Chitin Forge (mutates workers into soldiers): an armoured mound clad in
## overlapping chitin plates around a glowing amber vent, like a smithy.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("ChitinForge", size, "ants")
	var b := r.body
	var glow_c: Color = B.GLOW.forge
	var profile := PackedVector2Array([Vector2(1.9, 0), Vector2(1.8, 0.45), Vector2(1.45, 1.0), Vector2(0.75, 1.35),
		Vector2(0.55, 1.4), Vector2(0.0, 1.35)])
	B.mound(b, "forge", profile, B.soil(true), 0.12, 13)
	# Shingled plates: rows of curved chitin scales, team-tinted top row.
	var plate := B.chitin(team)
	for row in 3:
		var y := 0.3 + row * 0.38
		var n := 10 - row * 2
		for i in n:
			var a := float(i) / n * TAU + row * 0.3
			var rr := B.lathe_radius(profile, y) + 0.04
			B.part(b, B.mesh("forge_plate", func(): return Kit.ellipsoid(Vector3(0.42, 0.06, 0.36),
					func(t: float) -> float: return 0.8 + 0.2 * t, 0.6, 8, 10)), B.team_plate(team) if row == 2 else plate,
					Vector3(cos(a) * rr, y, sin(a) * rr), Basis(Vector3.UP, -a + PI * 0.5) * Basis(Vector3.RIGHT, -0.75))
	# Vent: a ring of fangs around a glowing pit.
	B.part(b, B.mesh("forge_vent", func(): return Kit.ellipsoid(Vector3(0.45, 0.08, 0.45))), B.glow(glow_c, 3.0), Vector3(0, 1.38, 0))
	for i in 6:
		var a := float(i) / 6 * TAU
		B.horn(b, Vector3(cos(a) * 0.62, 1.2, sin(a) * 0.62), -a + PI * 0.5, 0.7, 0.09, plate, 1.0)
	B.light(b, glow_c, 1.4, 3.5, Vector3(0, 1.9, 0))
	B.entrance(b, Vector3(0, 0, -1.85), 0.0, 0.45, 0.5, team, B.soil())
	# Two big mandible tusks flanking the door: "soldiers made here".
	for sx in [-1.0, 1.0]:
		B.horn(b, Vector3(sx * 0.75, 0.0, -1.7), sx * 0.4, 1.3, 0.15, plate, sx)
	return r
