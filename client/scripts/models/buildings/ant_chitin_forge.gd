## Chitin Forge (mutation, frontline: Worker -> Soldier).
## Brief: squat, wide, armoured: a mound roofed with ribbed team chitin plates
## like a shield wall, a central vent chimney with a hot orange glow.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("ChitinForge", size, "ants")
	var b := r.body
	var hot := Color(1.0, 0.5, 0.12)
	var profile := PackedVector2Array([Vector2(2.0, 0), Vector2(1.9, 0.45), Vector2(1.5, 0.95), Vector2(0.75, 1.2), Vector2(0.0, 1.22)])
	B.mound(b, "forge", profile, B.soil(true), 0.1, 13)
	var plate := B.chitin(team)
	for row in 3:
		var y := 0.3 + row * 0.33
		var n := 12 - row * 3
		for i in n:
			var a := float(i) / n * TAU + row * 0.25
			var rr := B.lathe_radius(profile, y) + 0.05
			B.part(b, B.mesh("forge_plate", func(): return Kit.ellipsoid(Vector3(0.44, 0.06, 0.36),
					func(t: float) -> float: return 0.8 + 0.2 * t, 0.6, 8, 10)), B.team_plate(team) if row != 1 else plate,
					Vector3(cos(a) * rr, y, sin(a) * rr), Basis(Vector3.UP, -a + PI * 0.5) * Basis(Vector3.RIGHT, -0.8))
	# Vent chimney with the forge fire.
	B.part(b, B.mesh("forge_chimney", func(): return Kit.lathe(PackedVector2Array([Vector2(0.5, 0), Vector2(0.42, 0.5),
			Vector2(0.36, 0.95), Vector2(0.44, 1.05), Vector2(0.3, 1.0)]), 16, 0.08, 4)), B.soil(true), Vector3(0, 1.1, 0))
	B.part(b, B.mesh("forge_fire", func(): return Kit.ellipsoid(Vector3(0.3, 0.06, 0.3))), B.glow(hot, 4.0), Vector3(0, 2.08, 0))
	var sparks := B.gem(r, b, Vector3(0, 2.3, 0), 0.08, B.glow(Color(1.0, 0.8, 0.4), 5.0))
	r.add_motion(sparks, "bob", 0.15, 3.0)
	B.light(b, hot, 1.4, 3.5, Vector3(0, 2.4, 0))
	B.entrance(b, Vector3(0, 0, -1.95), 0.0, 0.45, 0.5, team, B.soil())
	return r
