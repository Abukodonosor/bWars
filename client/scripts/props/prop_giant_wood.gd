## Giant wood that walls the world (big prop kit, docs/MAPS.md): a huge log
## lying along local X, the same log with a walkable bark ramp in the middle
## (a crossing point), a huge root arching over a lane (only its feet block)
## and a thorn bramble wall. Built with a log radius of 1 at scale 1; their
## footprints are rows of circles along X ("foot" in prop_table.gd), written
## to the map as world circles by tools/prop_walls.py. `lod` 1 halves segments.
extends RefCounted

const Kit = preload("prop_kit.gd")

const LOD := true

const BARK := Color("#6a4b30")
const BARK_DARK := Color("#4a3320")
const WOOD := Color("#c59a66")
const MOSS := Color("#4f7a35")
const ROOT := Color("#5a3d26")
const THORN := Color("#2f3b22")
const BRAMBLE := Color("#3d5a2a")
const BERRY := Color("#5a1f3a")

const HALF := 4.5


static func _n(n: int, lod: int) -> int:
	return maxi(5, n >> lod)


static func _log_part(a: Dictionary, x0: float, x1: float, lod: int) -> void:
	var span := x1 - x0
	Kit.add(a, Kit.cyl(1.0, 1.0, span, _n(14, lod)), Kit.at(Vector3((x0 + x1) / 2.0, 0.85, 0), Vector3.ONE, Vector3(0, 0, PI / 2)), BARK)
	Kit.add(a, Kit.cyl(0.95, 0.95, span * 0.8, _n(10, lod)),
		Kit.at(Vector3((x0 + x1) / 2.0, 1.25, 0.1), Vector3(1, 0.4, 1), Vector3(0, 0, PI / 2)), MOSS)


static func _end(a: Dictionary, x: float, lod: int) -> void:
	Kit.add(a, Kit.cyl(0.92, 0.92, 0.06, _n(14, lod)), Kit.at(Vector3(x, 0.85, 0), Vector3.ONE, Vector3(0, 0, PI / 2)), WOOD)


static func build(kind: String) -> ArrayMesh:
	return build_lod(kind, 0)


static func build_lod(kind: String, lod: int) -> ArrayMesh:
	var a := Kit.begin()
	match kind:
		"log_giant":
			_log_part(a, -HALF, HALF, lod)
			_end(a, -HALF, lod)
			_end(a, HALF, lod)
			Kit.add(a, Kit.cyl(0.25, 0.35, 1.6, _n(6, lod)), Kit.at(Vector3(1.2, 1.9, 0.4), Vector3.ONE, Vector3(0.5, 0, 0.3)), BARK_DARK)
		"log_crossing":
			# Two log ends with a trodden-down bark ramp between them (|x| < 1.6 is walkable).
			_log_part(a, -HALF, -1.6, lod)
			_log_part(a, 1.6, HALF, lod)
			for x in [-HALF, -1.6, 1.6, HALF]:
				_end(a, x, lod)
			Kit.add(a, Kit.box(Vector3(3.4, 0.18, 2.0)), Kit.at(Vector3(0, 0.12, 0)), BARK_DARK)
			var rungs := 5 if lod == 0 else 3
			for i in rungs:
				Kit.add(a, Kit.box(Vector3(0.22, 0.1, 1.9)), Kit.at(Vector3(-1.3 + 2.6 * i / (rungs - 1), 0.25, 0)), WOOD.darkened(0.2))
		"root_arch_giant":
			# A root rising from one foot (x = -4) over a lane to the other (x = 4).
			var n := 12 if lod == 0 else 7
			for i in n:
				var t0 := PI * i / n
				var t1 := PI * (i + 1) / n
				var p0 := Vector3(-4.0 * cos(t0), 4.2 * sin(t0), 0)
				var p1 := Vector3(-4.0 * cos(t1), 4.2 * sin(t1), 0)
				var mid := (p0 + p1) / 2.0
				var d := p1 - p0
				var r := 0.75 - 0.25 * sin((t0 + t1) / 2.0)
				Kit.add(a, Kit.cyl(r, r, d.length() + 0.25, _n(9, lod)),
					Kit.at(mid, Vector3.ONE, Vector3(0, 0, atan2(d.y, d.x) - PI / 2)), ROOT.lightened(0.04 * (i % 3)))
			for s in [-1.0, 1.0]:
				Kit.add(a, Kit.sphere(1.0, _n(10, lod), _n(5, lod)), Kit.at(Vector3(4.0 * s, 0.25, 0), Vector3(1.1, 0.5, 1.0)), ROOT.darkened(0.1))
		"bramble_wall":
			# A low wall of thorny canes along X (circles at x = -3, -1, 1, 3).
			var canes := 16 if lod == 0 else 8
			for i in canes:
				var x := -3.8 + 7.6 * float(i) / (canes - 1)
				var tilt := Vector3(0.5 * sin(i * 1.7), 0, 0.6 * cos(i * 2.3))
				Kit.add(a, Kit.cyl(0.06, 0.12, 3.0, 5), Kit.at(Vector3(x, 1.3, 0.3 * sin(i * 3.1)), Vector3.ONE, tilt), THORN)
			for i in 6:
				var x := -3.0 + 1.2 * i
				Kit.add(a, Kit.sphere(1.05, _n(10, lod), _n(5, lod)), Kit.at(Vector3(x, 1.0, 0.15 * (i % 2)), Vector3(1.0, 0.85, 0.9)),
					BRAMBLE.darkened(0.08 * (i % 3)))
			if lod == 0:
				for i in 7:
					Kit.add(a, Kit.sphere(0.16, 6, 3), Kit.at(Vector3(-3.2 + 1.05 * i, 1.6 + 0.3 * (i % 2), 0.8)), BERRY)
		_:
			return null
	return Kit.finish(a)
