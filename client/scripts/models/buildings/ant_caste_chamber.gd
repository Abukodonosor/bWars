## Caste Chamber (mutation, elite tier 2: Soldier -> Major).
## Brief: a domed chamber ringed by a colonnade of standing chitin pillars
## with team plates on the pillar tops and amber light inside the arches.
## Reads as a barracks or temple for elites.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("CasteChamber", size, "ants")
	var b := r.body
	var glow := B.main_glow()
	B.part(b, B.mesh("caste_base", func(): return Kit.lathe(PackedVector2Array([Vector2(2.0, 0), Vector2(1.95, 0.18),
			Vector2(0.0, 0.2)]), 24, 0.05, 2)), B.soil(true), Vector3.ZERO)
	B.mound(b, "caste_dome", PackedVector2Array([Vector2(1.3, 0.15), Vector2(1.28, 0.8), Vector2(1.05, 1.55), Vector2(0.6, 1.95),
			Vector2(0.0, 2.05)]), B.soil(), 0.06, 23)
	var pillar := B.chitin(team)
	for i in 10:
		var a := float(i) / 10 * TAU
		var at := Vector3(cos(a) * 1.65, 0.15, sin(a) * 1.65)
		B.part(b, B.mesh("caste_pillar", func(): return Kit.tube(PackedVector3Array([Vector3.ZERO, Vector3(0, 0.8, 0), Vector3(0, 1.55, 0)]),
				PackedFloat32Array([0.15, 0.12, 0.13]), 8)), pillar, at)
		B.part(b, B.mesh("caste_cap", func(): return Kit.ellipsoid(Vector3(0.22, 0.08, 0.22))), B.team_plate(team), at + Vector3(0, 1.62, 0))
		# Amber light between the pillars: the dome's arched windows.
		var wa := a + PI / 10
		B.part(b, B.mesh("caste_window", func(): return Kit.ellipsoid(Vector3(0.22, 0.32, 0.05))), B.glow(glow, 1.6),
				Vector3(cos(wa) * 1.3, 0.7, sin(wa) * 1.3), Basis.looking_at(Vector3(cos(wa), 0, sin(wa))))
	B.part(b, B.mesh("caste_lintel", func(): return B._ring_xz(1.65, 0.07)), pillar, Vector3(0, 1.72, 0))
	B.light(b, glow, 1.0, 3.5, Vector3(0, 0.8, -1.8))
	return r
