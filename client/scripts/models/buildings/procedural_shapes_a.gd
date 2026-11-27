## Procedural building shapes, part A: structures (spire, cluster, chimney,
## hole, thorn_wall, paper_nest, comb_block). Each takes the Prop root and
## the context from procedural_building.gd (seed, team, glow, materials).
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")

const SHAPES := ["spire", "cluster", "chimney", "hole", "thorn_wall", "paper_nest", "comb_block"]


static func _rng(ctx: Dictionary) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(ctx.seed)
	return rng


static func _base(b: Node3D, ctx: Dictionary, radius := 1.7, h := 0.3) -> void:
	var prof := PackedVector2Array([Vector2(radius, 0), Vector2(radius * 0.85, h), Vector2(0, h * 1.1)])
	B.part(b, B.mesh("pb_base_%s_%s_%s" % [radius, h, ctx.seed], func(): return Kit.lathe(prof, 18, 0.25, ctx.seed)),
			B.soil(true), Vector3.ZERO)


static func _glow_on(ctx: Dictionary) -> bool:
	return (ctx.glow as Color).a > 0.0


## Tower: a tall twisted spire with a glowing eye on top, ringed by thorns.
static func spire(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	var rng := _rng(ctx)
	var h := rng.randf_range(3.6, 4.6)
	_base(b, ctx, 1.4)
	B.spire(b, "pb_%s" % ctx.id, h, rng.randf_range(0.55, 0.75), ctx.main, rng.randf_range(0.8, 2.2), ctx.seed)
	for i in 4:
		var a := float(i) / 4 * TAU + 0.4
		B.horn(b, Vector3(cos(a), 0, sin(a)) * 0.75, -a, 1.1, 0.12, ctx.trim)
	B.part(b, B.mesh("pb_spire_collar", func(): return B._ring_xz(0.45, 0.07)), ctx.accent, Vector3(0, h * 0.72, 0))
	if _glow_on(ctx):
		B.gem(r, b, Vector3(0, h + 0.15, 0), 0.26, B.glow(ctx.glow, 2.2), float(ctx.seed))
		B.light(b, ctx.glow, 0.9, 4.0, Vector3(0, h, 0))


## House: a cluster of domed cells around a taller central cell.
static func cluster(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	var rng := _rng(ctx)
	_base(b, ctx)
	var n := rng.randi_range(4, 6)
	B.part(b, B.mesh("pb_cell_c", func(): return Kit.ellipsoid(Vector3(0.75, 1.1, 0.75))), ctx.main, Vector3(0, 0.75, 0))
	for i in n:
		var a := float(i) / n * TAU + rng.randf() * 0.4
		var s := rng.randf_range(0.42, 0.6)
		B.part(b, B.mesh("pb_cell", func(): return Kit.ellipsoid(Vector3(1, 0.9, 1))), ctx.main,
				Vector3(cos(a), 0, sin(a)) * 1.05 + Vector3(0, s * 0.6, 0), Basis.from_scale(Vector3.ONE * s))
	B.entrance(b, Vector3(0, 0.05, -0.72), 0.0, 0.42, 0.55, ctx.team if not ctx.neutral else null, ctx.trim)
	if _glow_on(ctx):
		B.gem(r, b, Vector3(0, 1.9, 0), 0.16, B.glow(ctx.glow, 1.8))


## Forge: squat furnace with a tall chimney spitting a glowing mouth.
static func chimney(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	var rng := _rng(ctx)
	var furnace := PackedVector2Array([Vector2(1.5, 0), Vector2(1.45, 0.6), Vector2(1.1, 1.1), Vector2(0.5, 1.3), Vector2(0, 1.32)])
	B.part(b, B.mesh("pb_furnace_%s" % ctx.seed, func(): return Kit.lathe(furnace, 18, 0.2, ctx.seed)), ctx.main, Vector3.ZERO)
	var cx := rng.randf_range(0.35, 0.6)
	var top := Vector3(cx, 3.6, 0.35)
	B.part(b, B.mesh("pb_chimney", func(): return Kit.tube(PackedVector3Array([Vector3(cx, 0.9, 0.35), Vector3(cx + 0.05, 2.2, 0.38),
			top]), PackedFloat32Array([0.42, 0.32, 0.36]), 10)), ctx.trim, Vector3.ZERO)
	var glow: Color = ctx.glow if _glow_on(ctx) else B.EMBER
	B.gem(r, b, top + Vector3(0, 0.12, 0), 0.24, B.glow(glow, 2.5))
	B.entrance(b, Vector3(0, 0.02, -1.25), 0.0, 0.5, 0.6, null, ctx.accent)
	B.part(b, B.mesh("pb_forge_mouth", func(): return Kit.ellipsoid(Vector3(0.38, 0.28, 0.05))), B.glow(glow, 2.0),
			Vector3(0, 0.3, -1.3))
	B.light(b, glow, 1.2, 4.0, Vector3(0, 0.8, -1.4))


## Tunnel: a dark hole with a raised rim, stones and a root arch.
static func hole(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	var rng := _rng(ctx)
	var rad := rng.randf_range(1.25, 1.55)
	var lip := PackedVector2Array([Vector2(rad * 1.25, 0), Vector2(rad * 1.1, 0.35), Vector2(rad * 0.82, 0.55),
		Vector2(rad * 0.62, 0.42), Vector2(rad * 0.58, 0.15)])
	B.part(b, B.mesh("pb_rim_%s" % ctx.seed, func(): return Kit.lathe(lip, 22, 0.28, ctx.seed)), ctx.main, Vector3.ZERO)
	B.part(b, B.mesh("pb_pit_%s" % rad, func(): return Kit.ellipsoid(Vector3(rad * 0.64, 0.02, rad * 0.64), Callable(), 1.0)),
			B.hole(), Vector3(0, 0.14, 0))
	B.pebbles(b, rad * 1.05, 9, ctx.seed, B.stone())
	B.part(b, B.mesh("pb_hole_arch_%s" % rad, func(): return B._arch(rad * 0.7, 0.6, 0.07)), ctx.trim, Vector3(0, 0.1, 0),
			Basis(Vector3.UP, rng.randf() * PI))
	if _glow_on(ctx):
		B.part(b, B.mesh("pb_pit_glow_%s" % rad, func(): return Kit.ellipsoid(Vector3(rad * 0.4, 0.02, rad * 0.4), Callable(), 1.0)),
				B.glow(ctx.glow, 0.8), Vector3(0, 0.1, 0))


## Wall: a long hedge of interlocking thorns across the footprint (X axis).
static func thorn_wall(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	var rng := _rng(ctx)
	B.part(b, B.mesh("pb_wall_berm", func(): return Kit.ellipsoid(Vector3(2.0, 0.35, 0.6))), B.soil(true), Vector3.ZERO)
	for i in 14:
		var x := lerpf(-1.8, 1.8, float(i) / 13) + rng.randf_range(-0.1, 0.1)
		var lean := rng.randf_range(-0.5, 0.5)
		B.horn(b, Vector3(x, 0.1, rng.randf_range(-0.3, 0.3)), lean + (PI if i % 2 else 0.0),
				rng.randf_range(0.9, 1.6), rng.randf_range(0.09, 0.15), ctx.trim)
	var vine := PackedVector3Array()
	var radii := PackedFloat32Array()
	for i in 7:
		vine.append(Vector3(lerpf(-1.9, 1.9, i / 6.0), 0.4 + sin(i * 1.7) * 0.25, cos(i * 1.3) * 0.25))
		radii.append(0.07)
	B.part(b, B.mesh("pb_vine_%s" % ctx.seed, func(): return Kit.tube(vine, radii, 6)), B.wood(), Vector3.ZERO)
	if _glow_on(ctx):
		for i in 5:
			B.part(b, B.mesh("pb_berry", func(): return Kit.ellipsoid(Vector3.ONE * 0.09, Callable(), 1.0, 6, 8)),
					B.glow(ctx.glow, 1.2), vine[i + 1] + Vector3(0, 0.12, 0))


## Paper nest: a striped hanging bulb on a stump, entrance hole at the bottom.
static func paper_nest(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	var rng := _rng(ctx)
	var h := rng.randf_range(2.3, 2.9)
	B.part(b, B.mesh("pb_stump", func(): return Kit.lathe(PackedVector2Array([Vector2(0.7, 0), Vector2(0.45, 0.4),
			Vector2(0.4, 0.9), Vector2(0, 0.92)]), 12, 0.2, 4)), B.wood(), Vector3.ZERO)
	var paper: Material = B.Mat.matte(Color(0.62, 0.55, 0.42), {"band_freq": 22.0, "band_axis": Vector3(0, 1, 0),
		"band_strength": 0.45, "mottling": 0.3, "rim": 0.3, "roughness": 0.85})
	B.part(b, B.mesh("pb_bulb_%s" % ctx.seed, func(): return Kit.ellipsoid(Vector3(1.05, h * 0.5, 1.05),
			func(t: float) -> float: return 0.9 + 0.1 * sin(t * PI * 9.0))), paper, Vector3(0, 0.9 + h * 0.5, 0))
	B.part(b, B.mesh("pb_nest_hole", func(): return Kit.ellipsoid(Vector3(0.28, 0.2, 0.06), Callable(), 1.0)), B.hole(),
			Vector3(0, 1.25, -0.98))
	B.part(b, B.mesh("pb_nest_band", func(): return B._ring_xz(1.02, 0.06)), ctx.accent, Vector3(0, 0.9 + h * 0.5, 0))
	if _glow_on(ctx):
		B.light(b, ctx.glow, 0.7, 3.0, Vector3(0, 1.2, -1.2))


## Honeycomb block: tiers of hex cells with honey, on a wax plinth.
static func comb_block(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	_base(b, ctx, 1.6, 0.2)
	var honey := B.sac(ctx.glow, Color(0.8, 0.5, 0.1), 0.6)
	B.comb(b, Vector3(0, 0.2, 0), 2, 0.34, 0.9, ctx.main, honey)
	B.comb(b, Vector3(0.3, 1.1, 0.2), 1, 0.3, 0.6, ctx.main, honey)
	B.banner(r, b, Vector3(-1.2, 0, -0.6), ctx.team)
