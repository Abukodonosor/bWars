## Desert cacti: tall saguaro with arms and round barrel cacti (both block
## pathing lightly, like mushroom stems), prickly-pear pads and small
## flowering cacti. Spines read as a thin pale shell just outside the body.
## Sway-free: cacti are stiff.
extends RefCounted

const Kit = preload("prop_kit.gd")

const SKIN := Color("#4f7d45")
const DARK := Color("#3b6236")
const SPINE := Color("#e8dfc2")
const BLOOM := Color("#e8557a")
const BLOOM_HEART := Color("#f6d35a")


## Body plus its spine shell (slightly larger, pale, low-poly).
static func _ribbed(a: Dictionary, top: float, bottom: float, h: float, xf: Transform3D) -> void:
	Kit.add(a, Kit.cyl(top, bottom, h, 10), xf, SKIN)
	Kit.add(a, Kit.cyl(top * 1.08, bottom * 1.08, h * 0.98, 5), xf, SPINE.darkened(0.15))
	Kit.add(a, Kit.sphere(top, 10, 5), Kit.at(xf.origin + xf.basis.y * (h / 2.0)), SKIN.lightened(0.05))


static func build(kind: String) -> ArrayMesh:
	var a := Kit.begin()
	match kind:
		"cactus_saguaro":
			# Footprint radius 0.45 at scale 1 (the trunk).
			_ribbed(a, 0.36, 0.45, 4.6, Kit.at(Vector3(0, 2.3, 0)))
			for side in [-1.0, 1.0]:
				var h := 1.6 if side < 0 else 2.2
				var x: float = side * 0.75
				Kit.add(a, Kit.cyl(0.2, 0.2, 0.8, 8), Kit.at(Vector3(side * 0.4, h, 0), Vector3.ONE, Vector3(0, 0, PI / 2)), DARK)
				_ribbed(a, 0.2, 0.24, 1.6, Kit.at(Vector3(x, h + 0.8, 0)))
			Kit.add(a, Kit.sphere(0.18, 6, 4), Kit.at(Vector3(0.05, 4.95, 0.1)), BLOOM)
		"cactus_barrel":
			# Footprint radius 0.6 at scale 1.
			Kit.add(a, Kit.sphere(0.6, 12, 8), Kit.at(Vector3(0, 0.6, 0), Vector3(1, 1.15, 1)), SKIN)
			Kit.add(a, Kit.sphere(0.64, 6, 5), Kit.at(Vector3(0, 0.6, 0), Vector3(1, 1.12, 1)), SPINE.darkened(0.2))
			for i in 5:
				var ang := TAU * i / 5.0
				Kit.add(a, Kit.sphere(0.1, 6, 3), Kit.at(Vector3(cos(ang) * 0.18, 1.3, sin(ang) * 0.18), Vector3(1, 0.5, 1)),
					BLOOM_HEART if i % 2 == 0 else BLOOM)
		"cactus_pear":
			var pads := [[Vector3(0, 0.5, 0), 0.0], [Vector3(0.35, 1.15, 0.05), 0.5], [Vector3(-0.35, 1.1, -0.05), -0.45],
				[Vector3(0.1, 1.75, 0.0), 0.1]]
			for p: Array in pads:
				Kit.add(a, Kit.sphere(0.4, 10, 6), Kit.at(p[0], Vector3(1, 1.25, 0.28), Vector3(0, 0.3, p[1])), SKIN.lightened(0.05))
				Kit.add(a, Kit.sphere(0.43, 6, 4), Kit.at(p[0], Vector3(1, 1.22, 0.24), Vector3(0, 0.3, p[1])), SPINE.darkened(0.25))
			Kit.add(a, Kit.sphere(0.1, 6, 3), Kit.at(Vector3(0.1, 2.25, 0)), Color("#b0305a"))
		"cactus_bloom":
			Kit.add(a, Kit.sphere(0.35, 10, 6), Kit.at(Vector3(0, 0.3, 0), Vector3(1, 0.9, 1)), DARK)
			Kit.add(a, Kit.sphere(0.38, 6, 4), Kit.at(Vector3(0, 0.3, 0), Vector3(1, 0.88, 1)), SPINE.darkened(0.2))
			for i in 6:
				var ang := TAU * i / 6.0
				Kit.add(a, Kit.sphere(0.16, 6, 3), Kit.at(Vector3(cos(ang) * 0.16, 0.66, sin(ang) * 0.16), Vector3(1.3, 0.25, 0.6),
					Vector3(0, -ang, 0.4)), BLOOM)
			Kit.add(a, Kit.sphere(0.08, 6, 3), Kit.at(Vector3(0, 0.7, 0)), BLOOM_HEART, 0.2)
		_:
			return null
	return Kit.finish(a)
