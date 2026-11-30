## Big rocks that wall the world (big prop kit, docs/MAPS.md): huge
## boulders (plain, mossy, cracked), standing stones, sandstone mesas for
## deserts and giant crystal clusters. Rock walls are 3 to 8 of these
## overlapping (tools/prop_walls.py), so each is one round footprint. Built
## with a footprint radius of 1 at scale 1: the map's scale is the radius in
## world units. `lod` 1 halves the segments.
extends RefCounted

const Kit = preload("prop_kit.gd")

const LOD := true

const GRANITE := Color("#7b7873")
const DARK := Color("#55524d")
const MOSS := Color("#4c7532")
const CRACK := Color("#2f2c29")
const SANDSTONE := Color("#c0714a")
const BAND := Color("#dc9a64")
const MENHIR := Color("#8a877f")
const CRYSTAL := Color("#9ad9ff")
const CRYSTAL_ROSE := Color("#e8a6ff")


static func _n(n: int, lod: int) -> int:
	return maxi(5, n >> lod)


static func _lump(a: Dictionary, lod: int, c: Color) -> void:
	Kit.add(a, Kit.sphere(1.0, _n(16, lod), _n(9, lod)), Kit.at(Vector3(0, 0.5, 0), Vector3(1.0, 0.78, 0.92)), c)
	Kit.add(a, Kit.sphere(0.6, _n(10, lod), _n(6, lod)), Kit.at(Vector3(0.35, 0.95, -0.2), Vector3(1.1, 0.7, 1.0)), c.lightened(0.06))
	if lod == 0:
		Kit.add(a, Kit.sphere(0.45, 9, 5), Kit.at(Vector3(-0.55, 0.3, 0.45), Vector3(1.2, 0.6, 1.0)), c.darkened(0.08))


static func build(kind: String) -> ArrayMesh:
	return build_lod(kind, 0)


static func build_lod(kind: String, lod: int) -> ArrayMesh:
	var a := Kit.begin()
	match kind:
		"boulder_huge":
			_lump(a, lod, GRANITE)
		"boulder_huge_mossy":
			_lump(a, lod, GRANITE.darkened(0.05))
			Kit.add(a, Kit.sphere(0.95, _n(16, lod), _n(7, lod)), Kit.at(Vector3(0, 0.82, 0), Vector3(1.0, 0.45, 0.9)), MOSS)
			Kit.add(a, Kit.sphere(0.55, _n(10, lod), _n(4, lod)), Kit.at(Vector3(0.3, 1.18, -0.2), Vector3(1.1, 0.35, 1.0)), MOSS.lightened(0.1))
		"boulder_huge_cracked":
			# Two halves split by a dark crack.
			for s in [-1.0, 1.0]:
				Kit.add(a, Kit.sphere(0.95, _n(14, lod), _n(8, lod)),
					Kit.at(Vector3(0.12 * s, 0.48, 0.05 * s), Vector3(0.55, 0.8, 0.92), Vector3(0, 0, 0.12 * s)), DARK.lightened(0.12))
			Kit.add(a, Kit.box(Vector3(0.08, 1.3, 1.6)), Kit.at(Vector3(0, 0.6, 0)), CRACK)
		"standing_stone":
			# A tall leaning menhir with a lichen band.
			Kit.add(a, Kit.box(Vector3(1.7, 5.2, 1.2)), Kit.at(Vector3(0, 2.5, 0), Vector3.ONE, Vector3(0.05, 0.3, 0.06)), MENHIR)
			Kit.add(a, Kit.sphere(0.9, _n(10, lod), _n(5, lod)), Kit.at(Vector3(0, 5.0, 0), Vector3(0.95, 0.4, 0.7)), MENHIR.lightened(0.05))
			Kit.add(a, Kit.box(Vector3(1.75, 0.5, 1.25)), Kit.at(Vector3(0.05, 1.6, 0), Vector3.ONE, Vector3(0.05, 0.3, 0.06)), MOSS.lightened(0.15))
		"mesa_sandstone":
			# A flat-topped sandstone table in bands (deserts and canyons).
			var bands := 5 if lod == 0 else 3
			for i in bands:
				var r := 1.0 - i * 0.04
				Kit.add(a, Kit.cyl(r - 0.02, r, 1.6 / bands, _n(14, lod)),
					Kit.at(Vector3(0, (i + 0.5) * 1.6 / bands, 0), Vector3.ONE, Vector3(0, i * 0.5, 0)), BAND if i % 2 else SANDSTONE)
			Kit.add(a, Kit.cyl(0.82, 0.86, 0.06, _n(14, lod)), Kit.at(Vector3(0, 1.63, 0)), SANDSTONE.lightened(0.12))
		"crystal_giant":
			# A rock foot with tall glowing crystal spires.
			Kit.add(a, Kit.sphere(1.0, _n(12, lod), _n(6, lod)), Kit.at(Vector3(0, 0.3, 0), Vector3(1, 0.45, 0.95)), DARK)
			var n := 7 if lod == 0 else 4
			for i in n:
				var ang := TAU * i / n
				var tilt := Vector3(sin(ang) * 0.45, 0, -cos(ang) * 0.45)
				var c := CRYSTAL if i % 3 else CRYSTAL_ROSE
				Kit.add(a, Kit.cyl(0.0, 0.3, 2.0 + 0.4 * (i % 3), 6), Kit.at(Vector3(cos(ang) * 0.5, 1.3, sin(ang) * 0.5), Vector3.ONE, tilt), c, 1.0)
			Kit.add(a, Kit.cyl(0.0, 0.45, 3.6, 6), Kit.at(Vector3(0, 2.1, 0)), CRYSTAL.lightened(0.15), 1.3)
		_:
			return null
	return Kit.finish(a)
