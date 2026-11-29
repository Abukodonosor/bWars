## Landmarks that make a map readable at a glance, insect scale: a giant cut
## stump and a giant seed for map centres, a crumbled pebble arch (old ruin),
## a lookout rock by each natural, low rings of an ancient clay nest and of a
## ruined pebble wall, a fallen log laid over each leaf bridge and low root
## humps along the root-and-stone ridges round high ground. Footprints at
## scale 1 per prop_table.gd. The lookout rock is decoration: neutral vision
## towers do not exist in the sim.
extends RefCounted

const Kit = preload("prop_kit.gd")

const BARK := Color("#5e4429")
const WOOD := Color("#c49a62")
const RING := Color("#a37b4c")
const MOSS := Color("#55803a")
const SEED := Color("#8a5a2b")
const STONE := Color("#8b867c")
const CLAY := Color("#9a6f45")
const ROOT := Color("#6b4a2c")


static func build(kind: String) -> ArrayMesh:
	var a := Kit.begin()
	match kind:
		"stump_giant":
			# Footprint radius 2.4: a cut trunk with flared roots and growth rings on top.
			Kit.add(a, Kit.cyl(2.2, 2.5, 3.2, 14), Kit.at(Vector3(0, 1.6, 0)), BARK)
			Kit.add(a, Kit.cyl(2.05, 2.05, 0.06, 14), Kit.at(Vector3(0, 3.22, 0)), WOOD)
			for i in 3:
				Kit.add(a, Kit.cyl(1.6 - i * 0.5, 1.6 - i * 0.5, 0.07, 14), Kit.at(Vector3(0, 3.24 + i * 0.01, 0)), RING.darkened(0.08 * i))
			for i in 6:
				var ang := TAU * i / 6.0 + 0.3
				Kit.add(a, Kit.cyl(0.25, 0.6, 2.2, 7), Kit.at(Vector3(cos(ang) * 2.5, 0.45, sin(ang) * 2.5), Vector3.ONE,
					Vector3(sin(ang) * 1.1, 0, -cos(ang) * 1.1)), BARK.darkened(0.1))
			Kit.add(a, Kit.sphere(1.0, 8, 4), Kit.at(Vector3(-1.2, 3.3, 0.6), Vector3(1.0, 0.2, 0.8)), MOSS)
		"seed_giant":
			# Footprint radius 1.6: a split acorn-like seed with its cap tipped aside.
			Kit.add(a, Kit.sphere(1.6, 14, 8), Kit.at(Vector3(0, 1.5, 0), Vector3(1, 1.15, 1)), SEED)
			Kit.add(a, Kit.sphere(1.3, 12, 6), Kit.at(Vector3(0.9, 3.0, 0.2), Vector3(1.2, 0.5, 1.2), Vector3(0, 0, -0.5)), SEED.darkened(0.35))
			Kit.add(a, Kit.cyl(0.15, 0.2, 0.9, 6), Kit.at(Vector3(1.0, 3.6, 0.2), Vector3.ONE, Vector3(0, 0, -0.5)), BARK)
			Kit.add(a, Kit.box(Vector3(0.12, 2.0, 1.6)), Kit.at(Vector3(-0.2, 1.6, 0), Vector3.ONE, Vector3(0, 0.4, 0)), Color("#e2cfa0"))
		"ruin_arch":
			# Footprint radius 1.2: two stacked-pebble pillars and a fallen lintel.
			for side in [-1.0, 1.0]:
				for i in 4:
					Kit.add(a, Kit.sphere(0.55 - i * 0.05, 8, 5), Kit.at(Vector3(side * 1.0, 0.45 + i * 0.75, 0), Vector3(1, 0.8, 1)),
						STONE.lightened(0.05 * (i % 2)))
			Kit.add(a, Kit.box(Vector3(2.8, 0.45, 0.7)), Kit.at(Vector3(0.3, 3.1, 0), Vector3.ONE, Vector3(0, 0, 0.12)), STONE.darkened(0.15))
			Kit.add(a, Kit.sphere(0.6, 8, 4), Kit.at(Vector3(0.4, 0.2, 0.9), Vector3(1.2, 0.4, 0.9)), MOSS)
		"lookout_rock":
			# Footprint radius 1.4: a leaning slab bugs climb for the view.
			Kit.add(a, Kit.sphere(1.4, 10, 6), Kit.at(Vector3(0, 0.8, 0), Vector3(1, 0.7, 0.9)), STONE)
			Kit.add(a, Kit.box(Vector3(1.2, 3.2, 0.9)), Kit.at(Vector3(0.2, 2.2, 0), Vector3.ONE, Vector3(0, 0.3, -0.25)), STONE.darkened(0.1))
			Kit.add(a, Kit.box(Vector3(1.4, 0.2, 1.0)), Kit.at(Vector3(0.6, 3.8, 0), Vector3.ONE, Vector3(0, 0.3, -0.25)), STONE.lightened(0.1))
		"nest_ancient":
			# Low ring of broken clay cells: walkable decoration.
			for i in 10:
				var ang := TAU * i / 10.0
				var hgt := 0.4 + 0.5 * float((i * 7) % 4) / 3.0
				Kit.add(a, Kit.cyl(0.42, 0.5, hgt, 6), Kit.at(Vector3(cos(ang) * 2.6, hgt / 2.0, sin(ang) * 2.6)), CLAY.darkened(0.05 * (i % 3)))
			Kit.add(a, Kit.cyl(2.3, 2.4, 0.06, 16), Kit.at(Vector3(0, 0.03, 0)), CLAY.darkened(0.3))
		"ruin_ring":
			# Low ruined pebble wall in a broken circle: walkable decoration.
			for i in 14:
				if i % 5 == 4:
					continue
				var ang := TAU * i / 14.0
				Kit.add(a, Kit.sphere(0.38, 7, 4), Kit.at(Vector3(cos(ang) * 2.4, 0.22, sin(ang) * 2.4), Vector3(1.3, 0.6, 1)),
					STONE.lerp(Color("#b0a690"), float(i % 3) / 3.0))
		"log_bridge":
			# A fallen log laid along a leaf bridge (the bridge itself is terrain).
			Kit.add(a, Kit.cyl(0.55, 0.6, 6.0, 10), Kit.at(Vector3(0, 0.35, 0), Vector3(1, 0.55, 1), Vector3(0, 0, PI / 2)), BARK)
			Kit.add(a, Kit.cyl(0.45, 0.45, 0.04, 10), Kit.at(Vector3(3.02, 0.35, 0), Vector3(1, 0.55, 1), Vector3(0, 0, PI / 2)), WOOD)
			Kit.add(a, Kit.sphere(0.6, 8, 4), Kit.at(Vector3(-1.0, 0.65, 0), Vector3(1.6, 0.12, 0.6)), MOSS)
		"root_low":
			# A low root hump that marks a ridge edge; walk over it.
			Kit.add(a, Kit.cyl(0.22, 0.32, 2.4, 6), Kit.at(Vector3(0, 0.12, 0), Vector3(1, 0.6, 1), Vector3(0, 0, PI / 2)), ROOT)
			Kit.add(a, Kit.cyl(0.1, 0.18, 1.0, 5), Kit.at(Vector3(0.8, 0.12, 0.4), Vector3(1, 0.6, 1), Vector3(0, 0.6, PI / 2)), ROOT)
		_:
			return null
	return Kit.finish(a)
