## Aphid Market (ant_trading_post; the Queen's item shop, docs/ITEMS.md).
## Brief: a low mound with an open counter of resin-glazed leaf, honeydew jars
## glowing on it and a fat green aphid behind; team plates on the counter.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("AphidMarket", size, "ants")
	var b := r.body
	B.mound(b, "market_mound", PackedVector2Array([Vector2(1.5, 0), Vector2(1.35, 0.35), Vector2(0.9, 0.62),
		Vector2(0.0, 0.7)]), B.soil(), 0.14, 41)
	# Leaf counter across the front, glazed with resin.
	B.part(b, B.mesh("market_counter", func(): return Kit.ellipsoid(Vector3(0.95, 0.06, 0.3), Callable(), 0.8, 10, 8)),
		B.resin(0.35), Vector3(0, 0.46, -1.05))
	# Honeydew jars on the counter.
	var honey := B.sac(B.GLOW.honey, Color(0.9, 0.62, 0.15), 0.8)
	for i in 3:
		B.part(b, B.mesh("market_jar", func(): return Kit.ellipsoid(Vector3(0.14, 0.2, 0.14), Callable(), 0.7, 8, 10)),
			honey, Vector3(-0.5 + i * 0.5, 0.62, -1.05))
	# A fat aphid behind the counter.
	B.part(b, B.mesh("market_aphid", func(): return Kit.ellipsoid(Vector3(0.38, 0.3, 0.5), Callable(), 0.6, 10, 12)),
		B.Mat.matte(Color(0.45, 0.78, 0.3), {"translucency": 0.4}), Vector3(0.3, 0.85, 0.1))
	for x in [-1.1, 1.1]:
		B.part(b, B.mesh("market_plate", func(): return Kit.ellipsoid(Vector3(0.2, 0.08, 0.14))), B.team_plate(team),
			Vector3(x, 0.4, -0.95), Basis(Vector3.RIGHT, 0.5))
	B.banner(r, b, Vector3(-1.0, 0.3, 0.6), team, 1.4)
	B.light(b, B.GLOW.honey, 0.6, 2.5, Vector3(0, 0.9, -1.1))
	return r
