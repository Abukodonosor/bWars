## Giant props for deserts and meadow edges (big prop kit, docs/MAPS.md): a
## columnar giant cactus (trunk radius 1 at scale 1), a giant ribcage lying
## along local X (footprint circles along X), a fallen giant leaf and a wall
## of tall grass tufts along X. The leaf and the grass wall are decoration
## (walkable); the grass sways. `lod` 1 halves the segments.
extends RefCounted

const Kit = preload("prop_kit.gd")

const LOD := true

const CACTUS := Color("#4f7d43")
const RIB := Color("#3e6634")
const SPINE := Color("#efe2b5")
const BLOOM := Color("#f2668b")
const BONE := Color("#e8dcc0")
const BONE_DARK := Color("#b9a988")
const LEAF := Color("#7f9a3a")
const VEIN := Color("#c4b25d")
const GRASS := Color("#6e9a3b")


static func _n(n: int, lod: int) -> int:
	return maxi(5, n >> lod)


static func build(kind: String) -> ArrayMesh:
	return build_lod(kind, 0)


static func build_lod(kind: String, lod: int) -> ArrayMesh:
	var a := Kit.begin()
	match kind:
		"cactus_giant":
			Kit.add(a, Kit.cyl(0.85, 1.0, 7.0, _n(12, lod)), Kit.at(Vector3(0, 3.5, 0)), CACTUS)
			Kit.add(a, Kit.sphere(0.85, _n(12, lod), _n(5, lod)), Kit.at(Vector3(0, 7.0, 0), Vector3(1, 0.6, 1)), CACTUS)
			var ribs := 8 if lod == 0 else 4
			for i in ribs:
				var ang := TAU * i / ribs
				Kit.add(a, Kit.box(Vector3(0.12, 6.6, 0.2)), Kit.at(Vector3(cos(ang) * 0.93, 3.4, sin(ang) * 0.93), Vector3.ONE, Vector3(0, -ang, 0)), RIB)
			for s in [-1.0, 1.0]:
				var y := 3.2 if s > 0 else 4.4
				Kit.add(a, Kit.cyl(0.42, 0.42, 1.4, _n(8, lod)), Kit.at(Vector3(1.4 * s, y, 0), Vector3.ONE, Vector3(0, 0, PI / 2)), CACTUS)
				Kit.add(a, Kit.cyl(0.38, 0.42, 2.2, _n(8, lod)), Kit.at(Vector3(2.0 * s, y + 1.1, 0)), CACTUS)
				Kit.add(a, Kit.sphere(0.38, _n(8, lod), _n(4, lod)), Kit.at(Vector3(2.0 * s, y + 2.2, 0)), CACTUS)
			Kit.add(a, Kit.sphere(0.3, 8, 4), Kit.at(Vector3(0.2, 7.4, 0.1), Vector3(1, 0.6, 1)), BLOOM)
		"bones_giant":
			# A bleached ribcage along X with the skull at +X (circles at x = -3, -1, 1, 3).
			Kit.add(a, Kit.cyl(0.35, 0.4, 8.0, _n(8, lod)), Kit.at(Vector3(0, 0.5, 0), Vector3.ONE, Vector3(0, 0, PI / 2)), BONE_DARK)
			var ribs := 7 if lod == 0 else 4
			for i in ribs:
				var x := -3.0 + 5.0 * float(i) / (ribs - 1)
				for s in [-1.0, 1.0]:
					Kit.add(a, Kit.cyl(0.14, 0.2, 3.0, 6), Kit.at(Vector3(x, 1.5, 0.75 * s), Vector3.ONE, Vector3(-0.5 * s, 0, 0)), BONE)
			Kit.add(a, Kit.sphere(1.1, _n(12, lod), _n(7, lod)), Kit.at(Vector3(3.6, 1.0, 0), Vector3(1.3, 0.85, 0.95)), BONE)
			Kit.add(a, Kit.sphere(0.28, 6, 3), Kit.at(Vector3(4.3, 1.3, 0.45)), BONE_DARK.darkened(0.5))
			Kit.add(a, Kit.sphere(0.28, 6, 3), Kit.at(Vector3(4.3, 1.3, -0.45)), BONE_DARK.darkened(0.5))
		"leaf_giant":
			# A fallen leaf lying flat (decoration), curled at the edges.
			Kit.add(a, Kit.sphere(1.0, _n(16, lod), _n(6, lod)), Kit.at(Vector3(0, 0.08, 0), Vector3(4.0, 0.08, 1.7)), LEAF)
			Kit.add(a, Kit.box(Vector3(7.6, 0.06, 0.12)), Kit.at(Vector3(0, 0.17, 0)), VEIN)
			for i in 4:
				var x := -2.4 + 1.6 * i
				for s in [-1.0, 1.0]:
					Kit.add(a, Kit.box(Vector3(1.4, 0.05, 0.08)), Kit.at(Vector3(x + 0.5, 0.16, 0.5 * s), Vector3.ONE, Vector3(0, 0.6 * s, 0)), VEIN)
		"grass_wall":
			# Tall grass tufts along X (decoration; soft plants sway).
			var blades := 28 if lod == 0 else 12
			for i in blades:
				var x := -4.0 + 8.0 * float(i) / (blades - 1)
				var z := 0.7 * sin(i * 2.7)
				var h := 3.5 + 1.5 * absf(sin(i * 1.3))
				var tilt := Vector3(0.25 * sin(i * 3.3), 0, 0.25 * cos(i * 1.9))
				Kit.add(a, Kit.cyl(0.02, 0.16, h, 4), Kit.at(Vector3(x, h / 2.0, z), Vector3(1, 1, 0.4), tilt),
					GRASS.lerp(Color("#a9b85a"), float(i % 5) / 6.0), 0.0, 1.0)
		_:
			return null
	return Kit.finish(a)
