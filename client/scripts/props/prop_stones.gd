## Giant stones: rounded and angular boulders with moss (blocking; footprint
## radius 1 at scale 1), small stones, pebbles and moss patches (decoration).
extends RefCounted

const Kit = preload("prop_kit.gd")

const STONE := Color("#8a857c")
const DARK := Color("#6a655d")
const MOSS := Color("#5b7d34")
## kind -> {big: casts shadows and is never LOD-culled, sway}
const KINDS := {
	"boulder_round": {"big": true}, "boulder_angular": {"big": true},
	"stone_small": {}, "pebble": {}, "moss_patch": {},
}


static func build(kind: String) -> ArrayMesh:
	var a := Kit.begin()
	match kind:
		"boulder_round":
			Kit.add(a, Kit.sphere(1.0, 12, 7), Kit.at(Vector3(0, 0.55, 0), Vector3(1.0, 0.75, 0.92)), STONE)
			Kit.add(a, Kit.sphere(0.55), Kit.at(Vector3(0.7, 0.3, 0.45), Vector3(1.0, 0.7, 0.9)), DARK)
			Kit.add(a, Kit.sphere(0.7), Kit.at(Vector3(-0.15, 1.05, -0.1), Vector3(1.1, 0.18, 0.9)), MOSS)
			Kit.add(a, Kit.sphere(0.35), Kit.at(Vector3(0.55, 0.75, -0.35), Vector3(1.0, 0.25, 0.8)), MOSS.lightened(0.1))
		"boulder_angular":
			Kit.add(a, Kit.box(Vector3(1.6, 1.2, 1.3)), Kit.at(Vector3(0, 0.5, 0), Vector3.ONE, Vector3(0.25, 0.6, 0.18)), STONE.darkened(0.05))
			Kit.add(a, Kit.cyl(0.35, 0.8, 1.6, 5), Kit.at(Vector3(0.45, 0.8, 0.3), Vector3.ONE, Vector3(0.2, 0.3, -0.25)), DARK)
			Kit.add(a, Kit.box(Vector3(0.9, 0.7, 0.8)), Kit.at(Vector3(-0.7, 0.3, 0.4), Vector3.ONE, Vector3(0.1, 1.1, 0.3)), STONE)
			Kit.add(a, Kit.sphere(0.5), Kit.at(Vector3(-0.2, 1.15, -0.2), Vector3(1.2, 0.15, 0.8)), MOSS)
		"stone_small":
			Kit.add(a, Kit.sphere(0.35, 8, 5), Kit.at(Vector3(0, 0.18, 0), Vector3(1.2, 0.7, 1.0)), STONE.lightened(0.05))
			Kit.add(a, Kit.sphere(0.2, 8, 5), Kit.at(Vector3(0.4, 0.1, 0.15), Vector3(1.1, 0.7, 1.0)), DARK)
		"pebble":
			Kit.add(a, Kit.sphere(0.6, 8, 5), Kit.at(Vector3(0, 0.25, 0), Vector3(1.3, 0.6, 1.0)), Color("#8d8a84"))
			Kit.add(a, Kit.sphere(0.35, 8, 5), Kit.at(Vector3(0.6, 0.15, 0.3), Vector3(1.2, 0.6, 1.0)), Color("#9e9b95"))
		"moss_patch":
			for i in 3:
				Kit.add(a, Kit.sphere(0.6, 8, 4), Kit.at(Vector3(0.5 * i - 0.5, 0.04, 0.3 * (i % 2)), Vector3(1.2, 0.1, 1.0)),
					MOSS.lightened(0.05 * i))
		_:
			return null
	return Kit.finish(a)
