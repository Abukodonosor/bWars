## More big mushrooms: glowing blue and amber caps, the red fly agaric with
## white spots and the tall parasol (stems block pathing; footprints per
## prop_table.gd at scale 1), bracket fungi on a log stub, fairy rings and
## coral-like branching fungus (decoration). Fungi do not sway.
extends RefCounted

const Kit = preload("prop_kit.gd")

const STEM := Color("#e6dcc6")
const BLUE := Color("#4fb8ff")
const AMBER := Color("#ffb347")
const RED := Color("#c8321f")
const SPOT := Color("#f6f0e2")
const PARASOL := Color("#b89a72")
const BRACKET := Color("#c98a3e")
const BARK := Color("#6e5033")
const CORAL := Color("#f07a63")


static func _cap(a: Dictionary, stem_r: float, h: float, cap_r: float, cap: Color, glow: float) -> void:
	Kit.add(a, Kit.cyl(stem_r * 0.7, stem_r, h, 10), Kit.at(Vector3(0, h / 2.0, 0)), STEM)
	Kit.add(a, Kit.cyl(cap_r * 0.9, cap_r * 0.9, 0.06, 14), Kit.at(Vector3(0, h - 0.02, 0)), cap.darkened(0.45), glow * 0.4)
	Kit.add(a, Kit.sphere(cap_r, 14, 7), Kit.at(Vector3(0, h, 0), Vector3(1, 0.45, 1)), cap, glow)


static func build(kind: String) -> ArrayMesh:
	var a := Kit.begin()
	match kind:
		"cap_glow_blue":
			_cap(a, 0.4, 2.4, 1.3, BLUE, 1.3)
			Kit.add(a, Kit.cyl(0.07, 0.1, 0.8, 5), Kit.at(Vector3(0.75, 0.4, -0.3)), STEM)
			Kit.add(a, Kit.sphere(0.3, 8, 4), Kit.at(Vector3(0.75, 0.82, -0.3), Vector3(1, 0.5, 1)), BLUE, 1.1)
		"cap_glow_amber":
			_cap(a, 0.4, 1.9, 1.1, AMBER, 1.1)
			for i in 3:
				var ang := TAU * i / 3.0 + 0.7
				Kit.add(a, Kit.sphere(0.22, 8, 4), Kit.at(Vector3(cos(ang) * 0.75, 0.25, sin(ang) * 0.75), Vector3(1, 0.6, 1)), AMBER, 0.9)
		"fly_agaric":
			_cap(a, 0.45, 2.6, 1.4, RED, 0.0)
			Kit.add(a, Kit.cyl(0.55, 0.45, 0.12, 10), Kit.at(Vector3(0, 1.7, 0)), SPOT.darkened(0.05))
			for i in 9:
				var ang := TAU * i / 9.0 + 0.2
				var r := 0.5 + 0.45 * float(i % 3) / 2.0
				var y := 2.6 + 0.63 * sqrt(maxf(0.0, 1.0 - pow(r / 1.4, 2)))
				Kit.add(a, Kit.sphere(0.13, 6, 3), Kit.at(Vector3(cos(ang) * r, y, sin(ang) * r), Vector3(1, 0.4, 1)), SPOT)
			Kit.add(a, Kit.sphere(0.15, 6, 3), Kit.at(Vector3(0, 3.24, 0), Vector3(1, 0.4, 1)), SPOT)
		"parasol_tall":
			Kit.add(a, Kit.cyl(0.18, 0.3, 4.6, 8), Kit.at(Vector3(0, 2.3, 0)), STEM.darkened(0.05))
			# The ring (annulus) on the stem.
			Kit.add(a, Kit.cyl(0.38, 0.32, 0.12, 8), Kit.at(Vector3(0, 3.2, 0)), STEM)
			Kit.add(a, Kit.cyl(0.15, 1.9, 0.55, 16), Kit.at(Vector3(0, 4.75, 0)), PARASOL)
			Kit.add(a, Kit.sphere(0.3, 8, 4), Kit.at(Vector3(0, 5.05, 0), Vector3(1, 0.6, 1)), PARASOL.darkened(0.3))
		"bracket_fungus":
			Kit.add(a, Kit.cyl(0.45, 0.5, 1.2, 9), Kit.at(Vector3(0, 0.6, 0)), BARK)
			for i in 4:
				var ang := 0.6 * i - 0.6
				var y := 0.35 + 0.25 * i
				Kit.add(a, Kit.cyl(0.42 - 0.05 * i, 0.38 - 0.05 * i, 0.08, 10),
					Kit.at(Vector3(cos(ang) * 0.5, y, sin(ang) * 0.5), Vector3(1, 1, 0.6), Vector3(0, -ang, 0)),
					BRACKET.lightened(0.07 * i))
		"fairy_ring":
			for i in 10:
				var ang := TAU * i / 10.0
				var h := 0.25 + 0.1 * (i % 3)
				var p := Vector3(cos(ang), 0, sin(ang)) * 1.2
				Kit.add(a, Kit.cyl(0.04, 0.05, h, 5), Kit.at(p + Vector3(0, h / 2.0, 0)), STEM)
				Kit.add(a, Kit.sphere(0.13, 6, 3), Kit.at(p + Vector3(0, h, 0), Vector3(1, 0.5, 1)), Color("#d8c3a0").darkened(0.05 * (i % 3)))
		"coral_fungus":
			for i in 6:
				var ang := TAU * i / 6.0
				var tilt := Vector3(sin(ang) * 0.4, 0, -cos(ang) * 0.4)
				var base := Vector3(cos(ang) * 0.15, 0, sin(ang) * 0.15)
				Kit.add(a, Kit.cyl(0.05, 0.09, 0.9, 5), Kit.at(base + Vector3(0, 0.42, 0), Vector3.ONE, tilt), CORAL)
				var tip := base + Basis.from_euler(tilt) * Vector3(0, 0.9, 0)
				for j in 2:
					var t2 := tilt + Vector3(0.5 * (j * 2 - 1), 0, 0.3)
					Kit.add(a, Kit.cyl(0.02, 0.05, 0.45, 4), Kit.at(tip + Vector3(0, 0.15, 0), Vector3.ONE, t2), CORAL.lightened(0.15), 0.15)
		_:
			return null
	return Kit.finish(a)
