## Fungus Garden (ant_house; supply +8, cheap, 1 worker).
## Brief: low, wide, flat mound (knee height) covered in pale mushroom caps of
## mixed sizes with a soft cream-white glow; no amber holes. Reads as a farm.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("FungusGarden", size, "ants")
	var b := r.body
	B.mound(b, "fungus_flat", PackedVector2Array([Vector2(2.0, 0), Vector2(1.9, 0.22), Vector2(1.5, 0.38), Vector2(0.0, 0.45)]),
			B.soil(), 0.12, 21)
	var cap := B.Mat.glow(Color(1.0, 0.95, 0.82), 0.35, {"base_color": Color(0.9, 0.86, 0.75), "translucency": 0.8,
		"roughness": 0.6, "fresnel_glow": 0.5, "mottling": 0.2, "mottle_scale": 12.0})
	var stem := B.Mat.matte(Color(0.82, 0.8, 0.72), {"translucency": 0.5})
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	for i in 22:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * 1.55
		var s := rng.randf_range(0.5, 1.3) if i > 3 else rng.randf_range(1.6, 2.0)
		var y := 0.45 - (d / 1.6) * 0.3
		var at := Vector3(cos(a) * d, y, sin(a) * d)
		B.part(b, B.mesh("fungus_stem", func(): return Kit.limb(0.3, 0.045, 0.035, 1.0, 7)), stem, at,
				Basis(Vector3.BACK, PI * 0.5).scaled(Vector3.ONE * s))
		B.part(b, B.mesh("fungus_cap", func(): return Kit.ellipsoid(Vector3(0.16, 0.07, 0.16),
				func(t: float) -> float: return 1.0 - 0.15 * t, 0.7, 10, 12)), cap, at + Vector3(0, 0.3 * s, 0),
				Basis.IDENTITY.scaled(Vector3.ONE * s))
	# Team-coloured chitin markers at the edge: whose farm it is.
	for i in 4:
		var a := float(i) / 4 * TAU + 0.4
		B.part(b, B.mesh("fungus_marker", func(): return Kit.ellipsoid(Vector3(0.16, 0.06, 0.1))), B.team_plate(team),
				Vector3(cos(a) * 1.85, 0.2, sin(a) * 1.85), Basis(Vector3.UP, -a) * Basis(Vector3.BACK, 0.5))
	return r
