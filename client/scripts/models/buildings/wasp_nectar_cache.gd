## Paper Comb Larder (wasp food drop-off): a low slab of grey paper comb
## inside a papery rim; most cells are wax-capped, a few hold wriggling
## larvae, and nectar beads drip from the open cells' edges.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")
const F := preload("res://scripts/models/buildings/food_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("CombLarder", size, "ants")
	var b := r.body
	var paper := B.Mat.matte(Color(0.6, 0.58, 0.54), {"mottle_scale": 5.0, "mottling": 0.45, "band_freq": 22.0,
			"band_axis": Vector3(0, 1, 0), "band_strength": 0.35, "rim": 0.25})
	F.basin(b, "comb_rim", 1.9, 0.3, paper, 5)
	var nectar := B.Mat.glow(Color(1.0, 0.8, 0.25), 1.0, {"base_color": Color(1.0, 0.65, 0.1), "roughness": 0.04,
			"clearcoat": 1.0, "translucency": 0.9})
	var larva_m := B.Mat.matte(Color(0.95, 0.92, 0.82), {"translucency": 0.8, "roughness": 0.35, "clearcoat": 0.5})
	var cells := F.hex_grid(3, 0.36)
	for i in cells.size():
		var at := cells[i] + Vector3(0, 0.08, 0)
		if at.length() > 1.4:
			continue
		F.hex_cell(b, at, 0.19, 0.16, paper)
		match i % 5:
			0, 2, 3:   # wax cap
				B.part(b, B.mesh("comb_cap", func(): return Kit.ellipsoid(Vector3(0.15, 0.03, 0.15), Callable(), 1.0, 4, 6)),
						B.wax(), at + Vector3(0, 0.16, 0))
			1:         # open: a larva wriggling in the cell
				var l := B.part(b, B.mesh("comb_larva", func(): return Kit.ellipsoid(Vector3(0.08, 0.08, 0.12),
						func(t: float) -> float: return 0.8 + 0.2 * sin(t * PI * 4.0))), larva_m, at + Vector3(0, 0.12, 0),
						Basis(Vector3.RIGHT, -1.1))
				r.add_motion(l, "sway", 0.25, 2.2, i * 0.6)
			_:         # open: brimming nectar and a drip off the rim
				F.surface(b, "comb_nectar", 0.13, 0.0, nectar).position = at + Vector3(0, 0.14, 0)
				F.drip(r, b, at + Vector3(0.2, 0.1, 0), nectar, i * 0.8)
	B.part(b, B.mesh("comb_band", func(): return B._ring_xz(1.7, 0.05)), B.team_plate(team), Vector3(0, 0.29, 0))
	B.light(b, Color("ffd84a"), 0.7, 3.0, Vector3(0, 0.8, 0))
	return F.finish(r)
