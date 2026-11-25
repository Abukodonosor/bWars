## Silk Bazaar (spider_trading_post; the Matriarch's item shop, docs/ITEMS.md).
## Brief: a tented stall of silk sheets over three bone poles, wrapped bundles
## and trinkets hanging from guy-lines, teal light under the tent.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("SilkBazaar", size, "spiders")
	var b := r.body
	var tops: Array[Vector3] = []
	for i in 3:
		var a := float(i) / 3 * TAU + 0.3
		var foot := Vector3(cos(a) * 1.3, 0, sin(a) * 1.3)
		var top := Vector3(cos(a) * 0.35, 2.1, sin(a) * 0.35)
		tops.append(top)
		B.part(b, B.mesh("bazaar_pole_%d" % i, func(): return Kit.tube(PackedVector3Array([foot, (foot + top) * 0.5, top]),
			PackedFloat32Array([0.07, 0.055, 0.04]), 8)), B.bone(), Vector3.ZERO)
	B.part(b, B.mesh("bazaar_tent", func(): return B.web_sheet(0.25, 2.0, 1.45, 0.9, 6)), B.silk_sheet(), Vector3.ZERO)
	# Wrapped bundles and trinkets hanging under the tent.
	for i in 4:
		var a := float(i) / 4 * TAU
		B.cocoon(b, Vector3(cos(a) * 0.7, 0.75, sin(a) * 0.7), 0.13, 0.22, B.silk(), Vector3(cos(a) * 0.5, 1.6, sin(a) * 0.5))
	B.gem(r, b, Vector3(0, 1.05, 0), 0.12, B.glow(B.SILK_TEAL, 2.0))
	B.part(b, B.mesh("bazaar_pennant", func(): return B._leaf(0.5, 0.22)), B.team_silk(team), tops[0] + Vector3(0, 0.25, 0),
		Basis(Vector3.BACK, PI * 0.5))
	B.light(b, B.SILK_TEAL, 0.8, 3.0, Vector3(0, 1.0, 0))
	return r
