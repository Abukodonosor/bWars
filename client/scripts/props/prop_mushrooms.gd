## Big mushrooms: giant ones (stem blocks pathing, the broad cap is overhead
## decoration with a shadow), glowing ones and small clusters.
extends RefCounted

const Kit = preload("prop_kit.gd")

const STEM := Color("#e9e0cc")
const CAP := Color("#b5452f")
const GILL := Color("#7a5a44")
const SPOT := Color("#f4ecdc")
const GLOW := Color("#6fe8d4")
const KINDS := {"mushroom_giant": {"big": true}, "mushroom_glow": {"big": true}, "mushroom_cluster": {}}


static func build(kind: String) -> ArrayMesh:
	var a := Kit.begin()
	match kind:
		"mushroom_giant":
			# Footprint radius 0.5 at scale 1 (the stem).
			Kit.add(a, Kit.cyl(0.32, 0.5, 3.2, 10), Kit.at(Vector3(0, 1.6, 0)), STEM)
			Kit.add(a, Kit.cyl(0.6, 0.5, 0.25, 10), Kit.at(Vector3(0, 2.6, 0)), STEM.darkened(0.08))
			Kit.add(a, Kit.cyl(1.7, 1.7, 0.08, 16), Kit.at(Vector3(0, 3.15, 0)), GILL)
			Kit.add(a, Kit.sphere(1.8, 16, 8), Kit.at(Vector3(0, 3.2, 0), Vector3(1.0, 0.42, 1.0)), CAP)
			for i in 6:
				var ang := TAU * i / 6.0 + 0.3
				var r := 0.9 + 0.35 * (i % 2)
				Kit.add(a, Kit.sphere(0.18, 6, 4), Kit.at(Vector3(cos(ang) * r, 3.2 + 0.68 - r * 0.22, sin(ang) * r),
					Vector3(1, 0.4, 1)), SPOT)
		"mushroom_glow":
			Kit.add(a, Kit.cyl(0.25, 0.4, 2.0, 8), Kit.at(Vector3(0, 1.0, 0)), STEM.darkened(0.1))
			Kit.add(a, Kit.sphere(1.0, 12, 6), Kit.at(Vector3(0, 2.0, 0), Vector3(1.0, 0.5, 1.0)), GLOW, 1.2)
			Kit.add(a, Kit.cyl(0.08, 0.12, 0.9, 5), Kit.at(Vector3(0.7, 0.45, 0.3)), STEM)
			Kit.add(a, Kit.sphere(0.35, 8, 4), Kit.at(Vector3(0.7, 0.9, 0.3), Vector3(1.0, 0.5, 1.0)), GLOW, 1.0)
		"mushroom_cluster":
			for i in 4:
				var ang := TAU * i / 4.0 + 0.5
				var h := 0.5 + 0.25 * (i % 3)
				var p := Vector3(cos(ang), 0, sin(ang)) * (0.3 + 0.15 * (i % 2))
				Kit.add(a, Kit.cyl(0.06, 0.09, h, 6), Kit.at(p + Vector3(0, h / 2.0, 0)), STEM)
				Kit.add(a, Kit.sphere(0.26, 8, 4), Kit.at(p + Vector3(0, h, 0), Vector3(1, 0.5, 1)), CAP.lightened(0.08 * i))
		_:
			return null
	return Kit.finish(a)
