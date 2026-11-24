## Silk Loom (mutates spiderlings into weavers): a huge vertical orb web
## strung in a frame of two bent branches, with silver-blue dew glints.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("SilkLoom", size, "spiders")
	var b := r.body
	var glow_c: Color = B.GLOW.silk
	for sx in [-1.0, 1.0]:
		var path := Kit.smooth_path(PackedVector3Array([Vector3(sx * 1.6, 0.13, 0), Vector3(sx * 1.75, 1.4, 0.1),
				Vector3(sx * 1.4, 2.8, 0), Vector3(sx * 0.6, 3.4, -0.1)]), PackedFloat32Array([0.13, 0.1, 0.08, 0.05]), 4)
		B.part(b, B.mesh("loom_branch_%s" % sx, func(): return Kit.tube(path[0], path[1], 8)), B.wood(), Vector3.ZERO)
	B.orb_web(b, Vector3(0, 1.75, 0), 1.45)
	for i in 8:
		var a := float(i) / 8 * TAU
		B.strand(b, Vector3(cos(a), sin(a), 0) * 1.45 + Vector3(0, 1.75, 0),
				Vector3(signf(cos(a)) * 1.55, clampf(1.75 + sin(a) * 1.7, 0.0, 3.2), 0.0), 0.0, 0.012)
	var dew := B.glow(glow_c, 1.8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2
	for i in 14:
		var a := rng.randf() * TAU
		var d := rng.randf_range(0.3, 1.3)
		B.part(b, B.mesh("loom_dew", func(): return Kit.ellipsoid(Vector3.ONE * 0.04, Callable(), 1.0, 5, 6)), dew,
				Vector3(cos(a) * d, 1.75 + sin(a) * d, 0.02))
	B.part(b, B.mesh("loom_hub", func(): return Kit.ellipsoid(Vector3(0.18, 0.18, 0.08))), B.team_plate(team), Vector3(0, 1.75, 0))
	B.mound(b, "loom_base", PackedVector2Array([Vector2(1.9, 0), Vector2(1.6, 0.2), Vector2(0.0, 0.25)]), B.stone(), 0.25, 8)
	B.light(b, glow_c, 0.7, 3.0, Vector3(0, 1.75, -0.5))
	return r
