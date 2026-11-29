## Snow bits (cheap): bluish frozen pebbles, icicle clusters that catch a
## little light, and snow-capped rocks (block pathing; footprint radius 1 at
## scale 1).
extends RefCounted

const Kit = preload("prop_kit.gd")

const ICE := Color("#bfe3f2")
const FROST := Color("#9fb7c6")
const SNOW := Color("#f2f6f8")
const ROCK := Color("#6d7178")


static func build(kind: String) -> ArrayMesh:
	var a := Kit.begin()
	match kind:
		"pebble_frozen":
			for i in 5:
				var ang := TAU * i / 5.0 + 0.3
				var r := 0.2 + 0.25 * (i % 3)
				Kit.add(a, Kit.sphere(0.16 + 0.04 * (i % 2), 7, 4), Kit.at(Vector3(cos(ang) * r, 0.08, sin(ang) * r), Vector3(1.2, 0.6, 1)),
					FROST.lerp(ICE, float(i % 3) / 2.0), 0.1)
		"icicle_cluster":
			Kit.add(a, Kit.sphere(0.5, 8, 4), Kit.at(Vector3(0, 0.1, 0), Vector3(1.2, 0.3, 1)), SNOW)
			for i in 7:
				var ang := TAU * i / 7.0
				var h := 0.6 + 0.35 * (i % 3)
				Kit.add(a, Kit.cyl(0.0, 0.08, h, 5), Kit.at(Vector3(cos(ang) * 0.3, h / 2.0, sin(ang) * 0.3), Vector3.ONE,
					Vector3(sin(ang) * 0.25, 0, -cos(ang) * 0.25)), ICE, 0.35)
		"rock_snowcap":
			Kit.add(a, Kit.sphere(1.0, 10, 6), Kit.at(Vector3(0, 0.6, 0), Vector3(1, 0.8, 0.9)), ROCK)
			Kit.add(a, Kit.sphere(0.9, 10, 5), Kit.at(Vector3(0, 0.95, 0), Vector3(1.02, 0.4, 0.92)), SNOW)
			Kit.add(a, Kit.sphere(0.35, 7, 4), Kit.at(Vector3(0.7, 0.15, 0.4), Vector3(1.2, 0.3, 1)), SNOW.darkened(0.04))
		_:
			return null
	return Kit.finish(a)
