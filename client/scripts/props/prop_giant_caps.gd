## Giant mushrooms that wall the world (docs/MAPS.md, big prop kit): the red
## toadstool, the brown parasol, the glowing blue cap, orange bracket shelves
## on a rotten stump and a towering stalk with a tiny cap. Built with a stem
## (or stump) radius of 1 at scale 1, so the map's scale is the stem radius in
## world units and the footprint in prop_table.gd is 1. `lod` 1 halves the
## segments (Low quality, far chunks).
extends RefCounted

const Kit = preload("prop_kit.gd")

## Tells prop_field.gd that build_lod() takes a detail level.
const LOD := true

const STEM := Color("#e9dfc8")
const GILL := Color("#cdb592")
const RED := Color("#c22d1b")
const SPOT := Color("#f7f1e3")
const PARASOL := Color("#9c7650")
const SCALE := Color("#6b4a2c")
const BLUE := Color("#3fa8ff")
const BRACKET := Color("#e0802c")
const BARK := Color("#5e4129")
const STALK := Color("#d8cfb2")


static func _n(n: int, lod: int) -> int:
	return maxi(5, n >> lod)


## Stem from the ground to `h`, flared at the foot, then a domed cap.
static func _mushroom(a: Dictionary, h: float, cap_r: float, squash: float, cap: Color, glow: float, lod: int) -> void:
	Kit.add(a, Kit.cyl(0.8, 1.0, h, _n(14, lod)), Kit.at(Vector3(0, h / 2.0, 0)), STEM)
	Kit.add(a, Kit.sphere(1.25, _n(14, lod), _n(6, lod)), Kit.at(Vector3(0, 0.15, 0), Vector3(1, 0.4, 1)), STEM.darkened(0.12))
	Kit.add(a, Kit.cyl(cap_r * 0.92, cap_r * 0.3, 0.3, _n(20, lod)), Kit.at(Vector3(0, h - 0.1, 0)), GILL, glow * 0.3)
	Kit.add(a, Kit.sphere(cap_r, _n(22, lod), _n(10, lod)), Kit.at(Vector3(0, h, 0), Vector3(1, squash, 1)), cap, glow)


static func build(kind: String) -> ArrayMesh:
	return build_lod(kind, 0)


static func build_lod(kind: String, lod: int) -> ArrayMesh:
	var a := Kit.begin()
	match kind:
		"toadstool_giant":
			# Cap 2.3 x stem: about 8 across at the largest scale.
			_mushroom(a, 4.2, 2.3, 0.5, RED, 0.0, lod)
			Kit.add(a, Kit.cyl(1.15, 0.95, 0.3, _n(14, lod)), Kit.at(Vector3(0, 3.0, 0)), SPOT.darkened(0.06))
			var spots := 14 if lod == 0 else 7
			for i in spots:
				var ang := TAU * i / spots + 0.3 * (i % 2)
				var r := 0.6 + 1.3 * float(i % 3) / 2.0
				var y := 4.2 + 2.3 * 0.5 * sqrt(maxf(0.0, 1.0 - pow(r / 2.3, 2)))
				Kit.add(a, Kit.sphere(0.24, 6, 3), Kit.at(Vector3(cos(ang) * r, y, sin(ang) * r), Vector3(1, 0.35, 1)), SPOT)
		"parasol_giant":
			# A wide, flat brown parasol with dark scales and a ring on the stem.
			Kit.add(a, Kit.cyl(0.55, 1.0, 6.5, _n(12, lod)), Kit.at(Vector3(0, 3.25, 0)), STEM.darkened(0.05))
			Kit.add(a, Kit.cyl(0.95, 0.7, 0.25, _n(12, lod)), Kit.at(Vector3(0, 4.6, 0)), STEM)
			Kit.add(a, Kit.cyl(0.3, 2.6, 0.7, _n(24, lod)), Kit.at(Vector3(0, 6.75, 0)), PARASOL)
			Kit.add(a, Kit.sphere(0.6, _n(10, lod), _n(5, lod)), Kit.at(Vector3(0, 7.1, 0), Vector3(1, 0.5, 1)), SCALE)
			var n := 10 if lod == 0 else 5
			for i in n:
				var ang := TAU * i / n
				Kit.add(a, Kit.sphere(0.22, 5, 3), Kit.at(Vector3(cos(ang) * 1.5, 6.95, sin(ang) * 1.5), Vector3(1.4, 0.3, 1)), SCALE)
		"glowcap_giant":
			# Glowing blue cap with two small glowing pups at the foot.
			_mushroom(a, 3.4, 2.0, 0.6, BLUE, 1.2, lod)
			for i in 2:
				var p := Vector3(1.5 - 3.0 * i, 0, 0.9 - 0.4 * i)
				Kit.add(a, Kit.cyl(0.2, 0.28, 1.0, _n(6, lod)), Kit.at(p + Vector3(0, 0.5, 0)), STEM)
				Kit.add(a, Kit.sphere(0.5, _n(10, lod), _n(5, lod)), Kit.at(p + Vector3(0, 1.0, 0), Vector3(1, 0.55, 1)), BLUE, 1.0)
		"bracket_giant":
			# A rotten stump (radius 1) ringed by orange bracket shelves.
			Kit.add(a, Kit.cyl(0.9, 1.0, 3.2, _n(12, lod)), Kit.at(Vector3(0, 1.6, 0)), BARK)
			Kit.add(a, Kit.cyl(0.85, 0.85, 0.1, _n(12, lod)), Kit.at(Vector3(0, 3.22, 0)), BARK.lightened(0.25))
			var shelves := 9 if lod == 0 else 5
			for i in shelves:
				var ang := TAU * i / shelves * 1.7
				var y := 0.6 + 0.3 * i
				var r := 1.0 - 0.04 * i
				Kit.add(a, Kit.cyl(0.85 - 0.04 * i, 0.75 - 0.04 * i, 0.16, _n(12, lod)),
					Kit.at(Vector3(cos(ang) * r, y, sin(ang) * r), Vector3(1, 1, 0.6), Vector3(0, -ang, 0)),
					BRACKET.lightened(0.04 * (i % 3)))
		"stalk_tower":
			# A towering thin stalk (radius 1 at the foot) with a tiny cap.
			Kit.add(a, Kit.cyl(0.35, 1.0, 11.0, _n(10, lod)), Kit.at(Vector3(0, 5.5, 0), Vector3.ONE, Vector3(0.03, 0, 0.02)), STALK)
			Kit.add(a, Kit.sphere(1.3, _n(12, lod), _n(5, lod)), Kit.at(Vector3(0, 0.2, 0), Vector3(1, 0.35, 1)), STALK.darkened(0.15))
			Kit.add(a, Kit.sphere(0.8, _n(12, lod), _n(6, lod)), Kit.at(Vector3(0.15, 11.1, 0.1), Vector3(1, 0.7, 1)), PARASOL.lightened(0.15))
		_:
			return null
	return Kit.finish(a)
