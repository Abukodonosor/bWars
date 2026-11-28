## Procedural building shapes, termite part: the Mound Cathedral (a tall
## ribbed clay mound crowned by a cluster of chimney spires, like the
## magnetic and cathedral mounds of real termites) and the mud wall (a
## thick, lumpy saliva-cemented rampart with soldier slits). Same contract
## as parts A and B (ctx from procedural_building.gd).
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")
const A := preload("res://scripts/models/buildings/procedural_shapes_a.gd")

const SHAPES := ["cathedral", "mud_wall"]


## Base: a wide ribbed mound, five chimney spires, glowing brood vents,
## a team-plated gate facing -Z.
static func cathedral(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	var rng := A._rng(ctx)
	var prof := PackedVector2Array([Vector2(1.95, 0), Vector2(1.7, 0.5), Vector2(1.25, 1.4), Vector2(0.8, 2.4),
		Vector2(0.45, 3.2), Vector2(0, 3.5)])
	B.part(b, B.mesh("pt_cathedral_%s" % ctx.seed, func(): return Kit.lathe(prof, 20, 0.35, ctx.seed)), ctx.main,
			Vector3.ZERO)
	# Chimney spires: the tallest in the middle, four around it.
	B.spire(b, "pt_cath_main", 5.2, 0.42, ctx.main, 0.6, ctx.seed)
	for i in 4:
		var a := float(i) / 4.0 * TAU + 0.5
		var at := Vector3(cos(a), 0, sin(a)) * 0.95
		var s := Node3D.new()
		s.position = at + Vector3(0, 1.0, 0)
		b.add_child(s)
		B.spire(s, "pt_cath_side_%d" % i, rng.randf_range(2.4, 3.2), 0.3, ctx.trim, 0.9, ctx.seed + i)
	# Ribs of darker clay running down the flanks.
	for i in 8:
		var a := float(i) / 8.0 * TAU
		B.horn(b, Vector3(cos(a), 0, sin(a)) * 1.6, -a, 1.4, 0.16, ctx.trim, 1.3)
	for i in 5:
		var a := rng.randf() * TAU
		var y := rng.randf_range(0.6, 2.2)
		var rr := B.lathe_radius(prof, y)
		B.part(b, B.mesh("pt_vent", func(): return Kit.ellipsoid(Vector3(0.16, 0.2, 0.05), Callable(), 1.0)),
				B.glow(ctx.glow, 1.5), Vector3(cos(a) * rr, y, sin(a) * rr), Basis(Vector3.UP, -a + PI * 0.5))
	B.entrance(b, Vector3(0, 0, -1.75), 0.0, 0.9, 0.8, ctx.team)
	B.part(b, B.mesh("pt_cath_collar", func(): return B._ring_xz(0.5, 0.08)), ctx.accent, Vector3(0, 3.0, 0))
	B.light(b, ctx.glow, 0.8, 5.0, Vector3(0, 2.0, -1.4))
	B.pebbles(b, 1.9, 8, ctx.seed, B.stone())


## Wall: three fused lumps of clay with dark slits and a team band.
static func mud_wall(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	for i in 3:
		var x := (i - 1) * 0.9
		var h := 1.2 + 0.25 * float((ctx.seed + i) % 3)
		var prof := PackedVector2Array([Vector2(0.75, 0), Vector2(0.65, h * 0.5), Vector2(0.4, h * 0.9), Vector2(0, h)])
		B.part(b, B.mesh("pt_wall_%s_%d" % [ctx.seed, i], func(): return Kit.lathe(prof, 12, 0.4, ctx.seed + i)), ctx.main,
				Vector3(x, 0, 0))
		B.part(b, B.mesh("pt_slit", func(): return Kit.ellipsoid(Vector3(0.18, 0.05, 0.04), Callable(), 1.0)), B.hole(),
				Vector3(x, h * 0.6, -0.5))
	B.part(b, B.mesh("pt_wall_band", func(): return Kit.ellipsoid(Vector3(1.6, 0.06, 0.62))), ctx.accent,
			Vector3(0, 0.45, 0))
