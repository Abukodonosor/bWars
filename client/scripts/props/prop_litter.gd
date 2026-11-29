## Ground litter: twigs, fallen logs (blocking), fallen leaves, pebbles, dew
## drops and drifting petals; plus the decor beside food nodes (berry bushes,
## sap beads, larva nests).
extends RefCounted

const Kit = preload("prop_kit.gd")

const BARK := Color("#6e5033")
const KINDS := {
	"twig_big": {}, "log_fallen": {"big": true}, "leaf_fallen": {"sway": true}, "pebbles": {}, "dew_drop": {},
	"petal": {"sway": true}, "berry_bush": {"sway": true}, "sap_bead": {}, "larva_nest": {},
}


static func build(kind: String) -> ArrayMesh:
	var a := Kit.begin()
	match kind:
		"twig_big":
			Kit.add(a, Kit.cyl(0.1, 0.14, 4.0, 6), Kit.at(Vector3(0, 0.14, 0), Vector3.ONE, Vector3(0, 0, PI / 2)), BARK)
			Kit.add(a, Kit.cyl(0.05, 0.08, 1.4, 5), Kit.at(Vector3(0.8, 0.3, 0.45), Vector3.ONE, Vector3(PI / 2.6, 0, PI / 2)), BARK)
		"log_fallen":
			# Footprint radius 1 at scale 1 (the middle of the log).
			Kit.add(a, Kit.cyl(0.85, 0.95, 4.2, 12), Kit.at(Vector3(0, 0.85, 0), Vector3.ONE, Vector3(0, 0, PI / 2)), BARK)
			Kit.add(a, Kit.cyl(0.7, 0.7, 0.05, 12), Kit.at(Vector3(2.12, 0.85, 0), Vector3.ONE, Vector3(0, 0, PI / 2)), Color("#c9a26b"))
			Kit.add(a, Kit.sphere(0.8, 8, 4), Kit.at(Vector3(-0.4, 1.6, 0), Vector3(1.6, 0.15, 0.8)), Color("#5b7d34"))
		"leaf_fallen":
			Kit.add(a, Kit.sphere(1.0, 10, 4), Kit.at(Vector3(0, 0.06, 0), Vector3(1.6, 0.05, 0.75)), Color("#b8782e"), 0.0, 0.25)
			Kit.add(a, Kit.box(Vector3(2.8, 0.04, 0.06)), Kit.at(Vector3(0, 0.1, 0)), Color("#8a5520"))
		"pebbles":
			for i in 3:
				Kit.add(a, Kit.sphere(0.22, 6, 4), Kit.at(Vector3(0.4 * i - 0.4, 0.1, 0.25 * (i % 2)), Vector3(1.2, 0.7, 1.0)),
					Color("#9a958d").darkened(0.06 * i))
		"dew_drop":
			Kit.add(a, Kit.sphere(0.35, 10, 6), Kit.at(Vector3(0, 0.3, 0), Vector3(1, 0.85, 1)), Color("#bfe6ff"), 0.6)
		"petal":
			Kit.add(a, Kit.sphere(0.4, 8, 4), Kit.at(Vector3(0, 0.6, 0), Vector3(1.2, 0.08, 0.6), Vector3(0.3, 0, 0.2)),
				Color("#f0a6c4"), 0.0, 1.0)
		"berry_bush":
			for i in 5:
				var ang := TAU * i / 5.0
				Kit.add(a, Kit.sphere(0.5, 8, 4), Kit.at(Vector3(cos(ang) * 0.5, 0.6, sin(ang) * 0.5), Vector3(1, 0.3, 0.6),
					Vector3(0, -ang, 0)), Color("#4f8a35"), 0.0, 0.6)
				Kit.add(a, Kit.sphere(0.16, 6, 4), Kit.at(Vector3(cos(ang + 0.6) * 0.35, 0.75, sin(ang + 0.6) * 0.35)), Color("#c8304a"))
		"sap_bead":
			Kit.add(a, Kit.sphere(0.4, 10, 6), Kit.at(Vector3(0, 0.35, 0), Vector3(1, 1.2, 1)), Color("#e8a33a"), 0.8)
			Kit.add(a, Kit.sphere(0.2, 8, 4), Kit.at(Vector3(0.45, 0.18, 0.2)), Color("#e8a33a"), 0.8)
		"larva_nest":
			Kit.add(a, Kit.cyl(0.8, 0.55, 0.35, 10), Kit.at(Vector3(0, 0.17, 0)), Color("#8a6a43"))
			for i in 3:
				var ang := TAU * i / 3.0
				Kit.add(a, Kit.sphere(0.24, 8, 4), Kit.at(Vector3(cos(ang) * 0.3, 0.42, sin(ang) * 0.3), Vector3(1.4, 0.8, 0.8),
					Vector3(0, -ang, 0)), Color("#f2ead8"), 0.15)
		_:
			return null
	return Kit.finish(a)
