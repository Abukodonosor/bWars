## Giant plants: towering grass blades, clover leaves, ferns, big flowers,
## dandelion puffs and vines sway in the wind; root arches block pathing.
extends RefCounted

const Kit = preload("prop_kit.gd")

const GRASS := Color("#6aa13f")
const LEAF := Color("#4f9a3f")
const STEM := Color("#4a7a2e")
const ROOT := Color("#6b4c32")
const KINDS := {
	"grass_blade": {"sway": true, "big": true}, "clover_leaf": {"sway": true}, "fern": {"sway": true},
	"flower_big": {"sway": true}, "dandelion": {"sway": true}, "vine": {}, "root_arch": {"big": true},
}


static func build(kind: String) -> ArrayMesh:
	var a := Kit.begin()
	match kind:
		"grass_blade":
			for i in 5:
				var ang := TAU * i / 5.0
				var h := 4.0 + 1.6 * ((i * 7) % 3) / 2.0
				Kit.add(a, Kit.cyl(0.0, 0.16, h, 4), Kit.at(Vector3(cos(ang) * 0.3, h / 2.0, sin(ang) * 0.3), Vector3(1, 1, 0.35),
					Vector3(sin(ang) * 0.22, ang, -cos(ang) * 0.22)), GRASS.lightened(0.05 * (i % 3)), 0.0, 1.0)
		"clover_leaf":
			Kit.add(a, Kit.cyl(0.05, 0.06, 1.3, 5), Kit.at(Vector3(0, 0.65, 0)), STEM, 0.0, 0.3)
			for i in 3:
				var ang := TAU * i / 3.0
				Kit.add(a, Kit.cyl(0.6, 0.6, 0.05, 12), Kit.at(Vector3(cos(ang) * 0.55, 1.3, sin(ang) * 0.55)), LEAF, 0.0, 0.6)
		"fern":
			for i in 6:
				var ang := TAU * i / 6.0
				Kit.add(a, Kit.box(Vector3(2.2, 0.04, 0.45)), Kit.at(Vector3(cos(ang) * 1.0, 0.9, sin(ang) * 1.0), Vector3.ONE,
					Vector3(0, -ang, 0.5)), LEAF.darkened(0.05 * (i % 2)), 0.0, 1.0)
		"flower_big":
			Kit.add(a, Kit.cyl(0.07, 0.1, 3.0, 6), Kit.at(Vector3(0, 1.5, 0)), STEM, 0.0, 0.6)
			for i in 5:
				var ang := TAU * i / 5.0
				Kit.add(a, Kit.sphere(0.45, 8, 4), Kit.at(Vector3(cos(ang) * 0.5, 3.0, sin(ang) * 0.5), Vector3(1.2, 0.15, 0.7),
					Vector3(0, -ang, 0)), Color("#e88fb5"), 0.0, 1.0)
			Kit.add(a, Kit.sphere(0.3, 8, 4), Kit.at(Vector3(0, 3.05, 0), Vector3(1, 0.6, 1)), Color("#f2c64a"), 0.2, 1.0)
		"dandelion":
			Kit.add(a, Kit.cyl(0.05, 0.07, 3.2, 5), Kit.at(Vector3(0, 1.6, 0)), STEM, 0.0, 0.6)
			Kit.add(a, Kit.sphere(0.7, 10, 6), Kit.at(Vector3(0, 3.4, 0)), Color(0.95, 0.95, 0.92), 0.25, 1.0)
		"vine":
			for i in 5:
				Kit.add(a, Kit.cyl(0.08, 0.1, 1.2, 5), Kit.at(Vector3(i * 0.9 - 1.8, 0.1, 0.3 * sin(i * 1.3)), Vector3.ONE,
					Vector3(0, 0.5 * sin(i * 1.7), PI / 2)), STEM.darkened(0.1))
				Kit.add(a, Kit.sphere(0.25, 6, 4), Kit.at(Vector3(i * 0.9 - 1.5, 0.15, 0.3 * sin(i * 1.3) + 0.2), Vector3(1, 0.2, 0.6)), LEAF)
		"root_arch":
			# Footprint radius 1 at scale 1: two feet and the arch between them.
			for i in 7:
				var t := PI * i / 6.0
				Kit.add(a, Kit.cyl(0.22, 0.26, 0.6, 6), Kit.at(Vector3(cos(t) * 1.0, sin(t) * 1.1, 0), Vector3.ONE, Vector3(0, 0, t)), ROOT)
		_:
			return null
	return Kit.finish(a)
