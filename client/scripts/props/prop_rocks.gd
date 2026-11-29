## More rocks: sandstone mesas with layered bands and hoodoos with cap stones
## (canyon), slate slabs, river pebbles, crystal-veined boulders (glowing
## veins), mossy boulders and round speckled egg stones. Big ones block
## pathing (footprints per prop_table.gd at scale 1).
extends RefCounted

const Kit = preload("prop_kit.gd")

const SANDSTONE := Color("#b5653d")
const BAND := Color("#d38a57")
const SLATE := Color("#4f5861")
const PEBBLE := Color("#9a958b")
const GRANITE := Color("#7c7a78")
const CRYSTAL := Color("#8fd8ff")
const MOSS := Color("#4f7a35")
const EGG := Color("#e2d6bd")


static func build(kind: String) -> ArrayMesh:
	var a := Kit.begin()
	match kind:
		"mesa":
			# Footprint radius 2.6 at scale 1: a flat-topped table in bands.
			for i in 5:
				var r := 2.6 - i * 0.12
				Kit.add(a, Kit.cyl(r - 0.05, r, 0.7, 9), Kit.at(Vector3(0, 0.35 + i * 0.7, 0), Vector3.ONE, Vector3(0, i * 0.4, 0)),
					BAND if i % 2 else SANDSTONE)
			Kit.add(a, Kit.cyl(2.1, 2.15, 0.15, 9), Kit.at(Vector3(0, 3.55, 0)), SANDSTONE.lightened(0.1))
			Kit.add(a, Kit.box(Vector3(1.2, 1.0, 1.0)), Kit.at(Vector3(2.4, 0.4, 0.6), Vector3.ONE, Vector3(0.2, 0.5, 0.3)), SANDSTONE.darkened(0.1))
		"hoodoo":
			# Footprint radius 0.7: a pillar of stacked lumps under a hard cap.
			for i in 5:
				var r := 0.7 - 0.12 * float(i % 3) - 0.05 * i
				Kit.add(a, Kit.sphere(r, 9, 5), Kit.at(Vector3(0.05 * sin(i), 0.45 + i * 0.8, 0), Vector3(1, 1.1, 1)),
					BAND if i % 2 else SANDSTONE)
			Kit.add(a, Kit.cyl(0.75, 0.6, 0.45, 8), Kit.at(Vector3(0.1, 4.4, 0), Vector3.ONE, Vector3(0.1, 0, 0.12)), GRANITE.darkened(0.2))
		"slate_slab":
			for i in 3:
				Kit.add(a, Kit.box(Vector3(1.6 - i * 0.35, 0.12, 1.0 - i * 0.2)),
					Kit.at(Vector3(i * 0.3, 0.06 + i * 0.12, i * 0.15), Vector3.ONE, Vector3(0.08, i * 0.6, 0.12 * (i - 1))),
					SLATE.lightened(0.06 * i))
		"river_pebbles":
			for i in 7:
				var ang := TAU * i / 7.0 + 0.4
				var r := 0.25 + 0.5 * float(i % 3) / 2.0
				Kit.add(a, Kit.sphere(0.14 + 0.05 * (i % 3), 8, 4), Kit.at(Vector3(cos(ang) * r, 0.06, sin(ang) * r),
					Vector3(1.3, 0.55, 1.0), Vector3(0, ang, 0)), PEBBLE.lerp(Color("#c7b9a0"), float(i % 4) / 4.0))
		"boulder_crystal":
			# Footprint radius 1.
			Kit.add(a, Kit.sphere(1.0, 10, 6), Kit.at(Vector3(0, 0.6, 0), Vector3(1, 0.8, 0.95)), GRANITE.darkened(0.15))
			for i in 5:
				var ang := TAU * i / 5.0
				var tilt := Vector3(sin(ang) * 0.5, 0, -cos(ang) * 0.5)
				Kit.add(a, Kit.cyl(0.0, 0.16, 0.9 + 0.2 * (i % 2), 6), Kit.at(Vector3(cos(ang) * 0.55, 1.05, sin(ang) * 0.55),
					Vector3.ONE, tilt), CRYSTAL, 1.0)
			Kit.add(a, Kit.cyl(0.0, 0.22, 1.4, 6), Kit.at(Vector3(0, 1.5, 0)), CRYSTAL.lightened(0.15), 1.3)
		"boulder_mossy":
			Kit.add(a, Kit.sphere(1.0, 12, 7), Kit.at(Vector3(0, 0.55, 0), Vector3(1.0, 0.8, 0.9)), GRANITE)
			Kit.add(a, Kit.sphere(0.95, 12, 6), Kit.at(Vector3(0, 0.85, 0), Vector3(1.0, 0.5, 0.88)), MOSS)
			Kit.add(a, Kit.sphere(0.5, 8, 4), Kit.at(Vector3(0.6, 0.15, 0.5), Vector3(1.2, 0.25, 1)), MOSS.lightened(0.1))
		"stone_egg":
			# Footprint radius 0.8: a smooth upright egg with speckles.
			Kit.add(a, Kit.sphere(0.8, 14, 8), Kit.at(Vector3(0, 1.0, 0), Vector3(1, 1.3, 1)), EGG)
			for i in 9:
				var ang := TAU * i / 9.0
				var y := 0.5 + 0.12 * (i % 5)
				var rr := 0.8 * sqrt(1.0 - pow((y - 1.0) / 1.04, 2))
				Kit.add(a, Kit.sphere(0.07, 5, 3), Kit.at(Vector3(cos(ang) * rr, y, sin(ang) * rr), Vector3(1, 1, 0.4),
					Vector3(0, -ang, 0)), Color("#7d6a55"))
		_:
			return null
	return Kit.finish(a)
