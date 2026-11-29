## Minerals resource node: a cracked rock bursting with blue crystals,
## chips scattered around, lit from inside. Untinted (neutral). Drawn at 0.7
## with a calm glow: patches hold fewer, richer nodes and must not dominate a base.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")
const SCALE := 0.7


static func build(_team := Color.WHITE, _size := 1.0) -> Node3D:
	var r := B.root("MineralsNode", 1.0, "neutral")
	# Inner node, so the depletion scale on the root and build anims on the body keep the 0.7.
	var b := Node3D.new()
	b.name = "Crystals"
	b.scale = Vector3.ONE * SCALE
	r.body.add_child(b)
	var stone := B.Mat.matte(B.STONE.darkened(0.1), {"mottle_scale": 3.0, "pitting": 0.3, "pit_scale": 26.0})
	var crystal := B.Mat.glow(Color(0.2, 0.6, 0.95), 0.16, {"base_color": Color(0.08, 0.38, 0.75),
			"fresnel_glow": 0.45, "roughness": 0.08, "rim": 0.6, "mottling": 0.15, "translucency": 0.8})
	var rock := PackedVector2Array([Vector2(1.0, 0), Vector2(0.95, 0.15), Vector2(0.7, 0.35),
		Vector2(0.3, 0.45), Vector2(0.0, 0.48)])
	B.part(b, B.mesh("min_rock", func(): return Kit.lathe(rock, 16, 0.3, 12)), stone, Vector3.ZERO)
	var shards := [[Vector3(0, 0.2, 0), 0.2, 1.25, 0.0, 0.0], [Vector3(0.32, 0.15, 0.1), 0.14, 0.8, 0.5, 0.0],
		[Vector3(-0.3, 0.15, 0.15), 0.15, 0.9, -0.45, 0.3], [Vector3(0.05, 0.15, -0.35), 0.13, 0.7, 0.2, -0.55],
		[Vector3(-0.15, 0.12, 0.45), 0.11, 0.55, -0.2, 0.6], [Vector3(0.5, 0.05, -0.3), 0.09, 0.4, 0.7, -0.5]]
	for i in shards.size():
		var s: Array = shards[i]
		B.part(b, B.mesh("crystal_%d" % i, func(): return Kit.crystal(s[1] * 1.3, s[2] * 1.3, 6)), crystal, s[0],
				Basis(Vector3.BACK, -s[3]) * Basis(Vector3.RIGHT, s[4]) * Basis(Vector3.UP, i * 0.7))
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	for i in 9:
		var a := rng.randf() * TAU
		var d := rng.randf_range(0.75, 1.15)
		B.part(b, B.mesh("crystal_chip_%d" % (i % 3), func(): return Kit.crystal(0.05 + (i % 3) * 0.015,
				0.14 + (i % 3) * 0.05, 5)), crystal, Vector3(cos(a) * d, 0.0, sin(a) * d),
				Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.BACK, rng.randf_range(-0.6, 0.6)))
	B.light(b, Color(0.35, 0.75, 1.0), 0.4, 1.8, Vector3(0, 0.9, 0))
	return r
