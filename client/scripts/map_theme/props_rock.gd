## Stone and cave props: stalagmites, stalactites, boulders, glowing crystals
## and fungus, hanging roots, pill bugs, damp moss. Procedural meshes only.
extends RefCounted

const Kit = preload("props_kit.gd")

const ROCK := Color("#57534e")
const TEAL := Color("#3fe0d0")
const AMBER := Color("#ffb347")


static func make(kind: String) -> Node3D:
	var r := Node3D.new()
	match kind:
		"stalagmite":
			Kit.part(r, Kit.cone(0.0, 0.55, 2.6), ROCK, Vector3(0, 1.3, 0))
			Kit.part(r, Kit.cone(0.0, 0.3, 1.3), ROCK.lightened(0.1), Vector3(0.5, 0.65, 0.3))
		"stalactite":
			# Hangs off the lip of the wall mass (the ceiling as the camera sees it).
			Kit.part(r, Kit.cone(0.5, 0.0, 2.4), ROCK.darkened(0.1), Vector3(0, 3.6, 0))
			Kit.part(r, Kit.cone(0.25, 0.0, 1.2), ROCK, Vector3(0.5, 4.0, 0.2))
			Kit.part(r, Kit.sphere(0.08), Color(0.75, 0.9, 1.0, 0.8), Vector3(0, 2.3, 0), Vector3.ONE, 1.0)
		"boulder":
			Kit.part(r, Kit.sphere(0.9), ROCK.darkened(0.15), Vector3(0, 0.45, 0), Vector3(1.3, 0.75, 1.0))
			Kit.part(r, Kit.sphere(0.45), ROCK, Vector3(0.8, 0.25, 0.4), Vector3(1.1, 0.7, 1.0))
		"crystal_teal", "crystal_amber":
			var c := TEAL if kind == "crystal_teal" else AMBER
			for i in 4:
				var a := TAU * i / 4.0 + 0.4
				Kit.part(r, Kit.cone(0.0, 0.22, 1.1 + 0.35 * (i % 3), 6), c, Vector3(cos(a) * 0.3, 0.55, sin(a) * 0.3),
					Vector3.ONE, 2.2, Vector3(sin(a) * 0.35, 0, -cos(a) * 0.35))
		"glow_fungus":
			for i in 5:
				var a := TAU * i / 5.0
				var p := Vector3(cos(a) * 0.45, 0, sin(a) * 0.45) * (0.5 + 0.2 * (i % 2))
				Kit.part(r, Kit.cone(0.05, 0.07, 0.5), Color("#cfe8e0"), p + Vector3(0, 0.25, 0))
				Kit.part(r, Kit.sphere(0.22), Color("#5cf2c8"), p + Vector3(0, 0.52, 0), Vector3(1, 0.45, 1), 1.6)
		"hanging_roots":
			for i in 5:
				var a := TAU * i / 5.0
				var ln := 3.0 + 0.6 * (i % 3)
				Kit.part(r, Kit.cone(0.09, 0.03, ln, 5), Color("#4a3322"),
					Vector3(cos(a) * 0.4, 5.2 - ln * 0.5, sin(a) * 0.4), Vector3.ONE, 0.0, Vector3(sin(a) * 0.12, 0, cos(a) * 0.12))
		"pill_bug":
			for i in 4:
				Kit.part(r, Kit.sphere(0.4), Color("#6d6f73").lightened(0.06 * (i % 2)), Vector3(-0.45 + 0.3 * i, 0.3, 0),
					Vector3(0.6, 0.8, 1.0))
		"damp_moss":
			for i in 3:
				Kit.part(r, Kit.sphere(0.6), Color("#3f5a2e").lightened(0.05 * i), Vector3(0.5 * i - 0.5, 0.05, 0.3 * (i % 2)),
					Vector3(1.2, 0.12, 1.0))
		_:
			r.free()
			return null
	return r
