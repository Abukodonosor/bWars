## Swamp bits: cattails and reeds (sway), lily pads lying on water with a
## flower, and arching mangrove roots (block pathing; footprint radius 1 at
## scale 1).
extends RefCounted

const Kit = preload("prop_kit.gd")

const STALK := Color("#5e7d3a")
const CAT := Color("#5b3a22")
const PAD := Color("#3f7f3a")
const LILY := Color("#f2c9dc")
const ROOT := Color("#5d4632")


static func build(kind: String) -> ArrayMesh:
	var a := Kit.begin()
	match kind:
		"cattail":
			for i in 5:
				var ang := TAU * i / 5.0
				var h := 2.6 + 0.4 * (i % 3)
				var p := Vector3(cos(ang), 0, sin(ang)) * 0.3
				Kit.add(a, Kit.cyl(0.03, 0.05, h, 5), Kit.at(p + Vector3(0, h / 2.0, 0)), STALK, 0.0, 1.0)
				if i % 2 == 0:
					Kit.add(a, Kit.cyl(0.11, 0.11, 0.6, 6), Kit.at(p + Vector3(0, h - 0.45, 0)), CAT, 0.0, 1.0)
				Kit.add(a, Kit.box(Vector3(0.08, h * 0.8, 0.02)), Kit.at(p * 1.6 + Vector3(0, h * 0.4, 0), Vector3.ONE,
					Vector3(0, -ang, 0.2)), STALK.lightened(0.08), 0.0, 1.0)
		"reed":
			for i in 8:
				var ang := TAU * i / 8.0
				var h := 1.8 + 0.5 * (i % 3)
				var tilt := Vector3(sin(ang) * 0.15, 0, -cos(ang) * 0.15)
				Kit.add(a, Kit.cyl(0.0, 0.05, h, 4), Kit.at(Vector3(cos(ang) * 0.2, h / 2.0, sin(ang) * 0.2), Vector3(1, 1, 0.4), tilt),
					STALK.lerp(Color("#a59a5a"), float(i % 3) / 3.0), 0.0, 1.0)
		"lily_pad":
			Kit.add(a, Kit.cyl(0.7, 0.7, 0.03, 14), Kit.at(Vector3(0, 0.02, 0)), PAD)
			Kit.add(a, Kit.cyl(0.45, 0.45, 0.035, 12), Kit.at(Vector3(1.0, 0.02, 0.4)), PAD.lightened(0.08))
			for i in 6:
				var ang := TAU * i / 6.0
				Kit.add(a, Kit.sphere(0.13, 6, 3), Kit.at(Vector3(cos(ang) * 0.12 - 0.1, 0.12, sin(ang) * 0.12 + 0.1),
					Vector3(1.4, 0.5, 0.6), Vector3(0, -ang, 0.5)), LILY)
			Kit.add(a, Kit.sphere(0.06, 5, 3), Kit.at(Vector3(-0.1, 0.17, 0.1)), Color("#f6d35a"), 0.2)
		"mangrove_root":
			# Root arches fanning out from a short trunk; footprint radius 1.
			Kit.add(a, Kit.cyl(0.3, 0.35, 1.4, 8), Kit.at(Vector3(0, 1.7, 0)), ROOT.lightened(0.05))
			for i in 6:
				var ang := TAU * i / 6.0
				for k in 4:
					var t := k / 3.0
					var r := 0.25 + 0.75 * t
					var y := 1.2 - 1.1 * t * t
					Kit.add(a, Kit.cyl(0.09, 0.11, 0.5, 5), Kit.at(Vector3(cos(ang) * r, y, sin(ang) * r), Vector3.ONE,
						Vector3(sin(ang) * 0.8 * t, 0, -cos(ang) * 0.8 * t)), ROOT.darkened(0.05 * (k % 2)))
		_:
			return null
	return Kit.finish(a)
