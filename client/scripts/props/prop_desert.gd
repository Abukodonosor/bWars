## Desert bits: bleached bones (a rib cage and a skull-like knob), rock
## arches (block pathing; footprint radius 1.2 at scale 1) and dry bushes
## (bare twigs that sway a little).
extends RefCounted

const Kit = preload("prop_kit.gd")

const BONE := Color("#ece3cf")
const BONE_DARK := Color("#c9bea6")
const ARCH := Color("#b8734a")
const ARCH_BAND := Color("#cf9260")
const TWIG := Color("#8a6f4e")


static func build(kind: String) -> ArrayMesh:
	var a := Kit.begin()
	match kind:
		"bones_bleached":
			Kit.add(a, Kit.cyl(0.06, 0.07, 1.8, 6), Kit.at(Vector3(0, 0.08, 0), Vector3.ONE, Vector3(0, 0, PI / 2)), BONE_DARK)
			for i in 5:
				var x := -0.6 + 0.3 * i
				for side in [-1.0, 1.0]:
					Kit.add(a, Kit.cyl(0.03, 0.045, 0.8, 5),
						Kit.at(Vector3(x, 0.3, side * 0.28), Vector3.ONE, Vector3(side * 0.9, 0, 0)), BONE)
			Kit.add(a, Kit.sphere(0.28, 8, 5), Kit.at(Vector3(1.1, 0.2, 0), Vector3(1.3, 0.8, 1)), BONE)
			Kit.add(a, Kit.sphere(0.07, 5, 3), Kit.at(Vector3(1.3, 0.28, 0.12)), Color("#3d342b"))
			Kit.add(a, Kit.sphere(0.07, 5, 3), Kit.at(Vector3(1.3, 0.28, -0.12)), Color("#3d342b"))
		"rock_arch":
			# Two legs (radius ~0.5) 1.4 apart under a banded span; footprint 1.2.
			for side in [-1.0, 1.0]:
				for i in 3:
					Kit.add(a, Kit.cyl(0.42, 0.5, 0.9, 7), Kit.at(Vector3(side * 0.75, 0.45 + i * 0.9, 0), Vector3(1, 1, 0.8),
						Vector3(0, 0, -side * 0.08 * i)), ARCH_BAND if i % 2 else ARCH)
			for i in 7:
				var t := PI * i / 6.0
				Kit.add(a, Kit.sphere(0.45, 8, 5), Kit.at(Vector3(cos(t) * 0.85, 2.7 + sin(t) * 0.55, 0), Vector3(1.1, 0.8, 0.75)),
					ARCH if i % 2 else ARCH_BAND)
		"bush_dry":
			for i in 9:
				var ang := TAU * i / 9.0
				var h := 0.9 + 0.3 * (i % 3)
				var tilt := Vector3(sin(ang) * 0.6, 0, -cos(ang) * 0.6)
				Kit.add(a, Kit.cyl(0.015, 0.04, h, 4), Kit.at(Basis.from_euler(tilt) * Vector3(0, h / 2.0, 0), Vector3.ONE, tilt),
					TWIG.darkened(0.06 * (i % 3)), 0.0, 1.0)
				Kit.add(a, Kit.sphere(0.05, 4, 3), Kit.at(Basis.from_euler(tilt) * Vector3(0, h, 0)), Color("#9a8a55"), 0.0, 1.0)
		_:
			return null
	return Kit.finish(a)
