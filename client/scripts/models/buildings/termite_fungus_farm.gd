## Fungus Garden (termite food drop-off): a wide clay bowl filled with
## comb-like beds of chewed wood, glowing fungus caps sprouting from the
## cells, and piles of wood pulp waiting to be planted around the rim.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")
const F := preload("res://scripts/models/buildings/food_kit.gd")

const GLOW := Color("b6ff7a")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("FungusGarden", size, "ants")
	var b := r.body
	var clay := B.Mat.matte(Color(0.55, 0.38, 0.24), {"mottle_scale": 4.0, "mottling": 0.55, "pitting": 0.45,
			"pit_scale": 26.0, "rim": 0.25})
	var comb := B.Mat.matte(Color(0.42, 0.3, 0.2), {"mottle_scale": 8.0, "mottling": 0.5, "pitting": 0.6,
			"pit_scale": 40.0, "roughness": 0.9})
	F.basin(b, "fungus_bowl", 1.9, 0.36, clay, 9)
	var cap := B.Mat.glow(GLOW, 1.2, {"base_color": Color(0.82, 0.86, 0.62), "translucency": 0.7, "roughness": 0.5})
	var cells := F.hex_grid(2, 0.42)
	for i in cells.size():
		var at := cells[i] + Vector3(0, 0.1, 0)
		F.hex_cell(b, at, 0.22, 0.12 + 0.04 * float(i % 3), comb)
		if i % 2 == 0:
			var g := B.part(b, B.mesh("fungus_cap", func(): return Kit.ellipsoid(Vector3(0.12, 0.08, 0.12),
					func(t: float) -> float: return 0.6 + 0.4 * sin(t * PI))), cap, at + Vector3(0, 0.2, 0))
			r.add_motion(g, "pulse", 0.06, 1.3, i * 0.7)
	# Wood pulp piles on the rim; the team band on the bowl's lip.
	var pulp := B.Mat.matte(Color(0.6, 0.45, 0.28), {"mottling": 0.6, "mottle_scale": 12.0, "roughness": 0.95})
	for k in 4:
		var a := k * 1.57 + 0.6
		B.mound(b, "fungus_pulp_%d" % k, PackedVector2Array([Vector2(0.36, 0), Vector2(0.28, 0.16), Vector2(0.12, 0.24),
				Vector2(0, 0.25)]), pulp, 0.3, 40 + k, Vector3(cos(a) * 1.55, 0.2, sin(a) * 1.55), 12)
	B.part(b, B.mesh("fungus_band", func(): return B._ring_xz(1.62, 0.05)), B.team_plate(team), Vector3(0, 0.36, 0))
	B.light(b, GLOW, 0.8, 3.0, Vector3(0, 0.8, 0))
	return F.finish(r)
