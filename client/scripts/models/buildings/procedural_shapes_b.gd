## Procedural building shapes, part B: landmarks and camps (mound, hollow_log,
## boulder, crystals, sacs, web, cup, camp). Same contract as part A.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")
const A := preload("res://scripts/models/buildings/procedural_shapes_a.gd")


## Mound: a lumpy clay tower with vents (termites, rogue ants, spores).
static func mound(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	var rng := A._rng(ctx)
	var h := rng.randf_range(2.4, 3.8)
	var prof := PackedVector2Array([Vector2(1.7, 0), Vector2(1.3, h * 0.25), Vector2(0.8, h * 0.6), Vector2(0.35, h * 0.92),
		Vector2(0, h)])
	B.part(b, B.mesh("pb_mound_%s" % ctx.seed, func(): return Kit.lathe(prof, 16, 0.45, ctx.seed)), ctx.main, Vector3.ZERO)
	for i in 3:
		var a := rng.randf() * TAU
		var y := rng.randf_range(0.3, 0.6) * h
		var rr := B.lathe_radius(prof, y)
		B.part(b, B.mesh("pb_vent", func(): return Kit.ellipsoid(Vector3(0.18, 0.16, 0.05), Callable(), 1.0)),
				B.glow(ctx.glow, 1.4) if A._glow_on(ctx) else B.hole(), Vector3(cos(a) * rr, y, sin(a) * rr),
				Basis(Vector3.UP, -a + PI * 0.5))
	B.pebbles(b, 1.6, 6, ctx.seed, B.stone())


## Log: a hollow fallen trunk lying across X (taverns, roosts, blockers).
static func hollow_log(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	var rng := A._rng(ctx)
	var rad := rng.randf_range(0.75, 0.95)
	var pts := PackedVector3Array([Vector3(-1.9, rad, 0), Vector3(0, rad * 1.05, 0.1), Vector3(1.9, rad * 0.95, 0)])
	B.part(b, B.mesh("pb_log_%s" % rad, func(): return Kit.tube(pts, PackedFloat32Array([rad, rad * 1.05, rad * 0.9]), 12,
			0.7, false, false)), B.wood(), Vector3.ZERO)
	for x in [-1.9, 1.9]:
		B.part(b, B.mesh("pb_log_end_%s" % rad, func(): return Kit.ellipsoid(Vector3(0.04, rad * 0.8, rad * 0.8), Callable(), 1.0)),
				B.hole(), Vector3(x, rad, 0))
	B.part(b, B.mesh("pb_log_branch", func(): return Kit.limb(1.2, 0.18, 0.07)), B.wood(), Vector3(0.4, rad * 1.6, 0),
			Basis(Vector3.BACK, 0.9))
	if A._glow_on(ctx):
		# Lantern sacs on the side: a lived-in log.
		for i in 3:
			var g := B.gem(r, b, Vector3(-0.9 + i * 0.9, rad * 0.6, -rad - 0.05), 0.13, B.glow(ctx.glow, 1.8), i)
			g.name = "Lantern%d" % i
		B.light(b, ctx.glow, 0.8, 3.5, Vector3(0, rad, -rad - 0.4))


## Boulder: a huge cracked pebble with moss.
static func boulder(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	B.part(b, B.mesh("pb_boulder_%s" % ctx.seed, func(): return Kit.lathe(PackedVector2Array([Vector2(1.6, 0),
			Vector2(1.75, 0.6), Vector2(1.4, 1.4), Vector2(0.7, 1.9), Vector2(0, 2.0)]), 14, 0.5, ctx.seed)), B.stone(), Vector3.ZERO)
	var moss := B.Mat.matte(Color(0.2, 0.3, 0.12), {"mottling": 0.5, "fuzz": 0.4, "rim": 0.3})
	B.part(b, B.mesh("pb_moss", func(): return Kit.ellipsoid(Vector3(0.9, 0.25, 0.8))), moss, Vector3(-0.3, 1.75, 0.2))
	B.pebbles(b, 1.8, 7, ctx.seed, B.stone())


## Crystals: a glowing cluster bursting from rock.
static func crystals(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	var rng := A._rng(ctx)
	A._base(b, ctx, 1.5, 0.35)
	var mat := B.Mat.glow(ctx.glow, 1.4, {"base_color": (ctx.glow as Color).darkened(0.4), "translucency": 0.9,
		"roughness": 0.1, "clearcoat": 1.0, "fresnel_glow": 1.0})
	for i in 7:
		var a := rng.randf() * TAU
		var d := 0.15 if i == 0 else rng.randf_range(0.4, 1.0)
		var h := 2.2 if i == 0 else rng.randf_range(0.8, 1.6)
		B.part(b, B.mesh("pb_xtal_%d" % (i % 3), func(): return Kit.crystal(0.24, 1.0)), mat,
				Vector3(cos(a) * d, 0.2, sin(a) * d),
				Basis(Vector3.UP, a) * Basis(Vector3.BACK, d * 0.35) * Basis.from_scale(Vector3(1, h, 1)))
	B.light(b, ctx.glow, 1.0, 4.0, Vector3(0, 1.2, 0))


## Sacs: pulsing glowing pods on a fleshy base (altars, labs, eggs, galls).
static func sacs(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	var rng := A._rng(ctx)
	A._base(b, ctx, 1.6, 0.35)
	var base_col := Color(0.85, 0.82, 0.7) if ctx.palette != "bees" else Color(0.9, 0.65, 0.2)
	var mat := B.sac(ctx.glow, base_col, 0.7)
	var n := rng.randi_range(4, 7)
	for i in n:
		var a := float(i) / n * TAU + rng.randf() * 0.5
		var d := 0.0 if i == 0 else rng.randf_range(0.6, 1.1)
		var s := 0.75 if i == 0 else rng.randf_range(0.35, 0.55)
		var sac := B.part(b, B.mesh("pb_sac", func(): return Kit.ellipsoid(Vector3(1, 1.3, 1))), mat,
				Vector3(cos(a) * d, 0.3 + s * 1.1, sin(a) * d), Basis.from_scale(Vector3.ONE * s))
		r.add_motion(sac, "pulse", 0.05, 1.6, i)
	if not ctx.neutral:
		B.banner(r, b, Vector3(1.3, 0, -0.9), ctx.team)
	B.light(b, ctx.glow, 0.8, 3.5, Vector3(0, 1.0, 0))


## Web: a huge orb web strung between two bent posts across X.
static func web(r: Node3D, _ctx: Dictionary) -> void:
	var b: Node3D = r.body
	for x in [-1.8, 1.8]:
		B.part(b, B.mesh("pb_web_post", func(): return Kit.tube(PackedVector3Array([Vector3.ZERO, Vector3(0.1, 1.4, 0),
				Vector3(0.0, 2.8, 0)]), PackedFloat32Array([0.16, 0.12, 0.07]), 8)), B.wood(), Vector3(x, 0, 0))
	var w := B.orb_web(b, Vector3(0, 1.5, 0), 1.6)
	w.name = "Web"
	for p in [Vector3(-1.8, 2.7, 0), Vector3(1.8, 2.7, 0), Vector3(-1.8, 0.2, 0), Vector3(1.8, 0.2, 0)]:
		B.strand(b, p, Vector3(0, 1.5, 0), 0.1)
	B.cocoon(b, Vector3(0.6, 1.2, 0.05), 0.16, 0.32, B.silk())


## Cup: a big cup of nectar or honey on a stem or pole.
static func cup(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	var rng := A._rng(ctx)
	var stem := rng.randf_range(0.3, 1.6)
	B.part(b, B.mesh("pb_cup_stem_%s" % stem, func(): return Kit.tube(PackedVector3Array([Vector3.ZERO, Vector3(0, stem, 0)]),
			PackedFloat32Array([0.35, 0.22]), 10)), ctx.trim, Vector3.ZERO)
	var bowl := PackedVector2Array([Vector2(0.2, 0), Vector2(1.1, 0.35), Vector2(1.5, 0.9), Vector2(1.35, 0.95),
		Vector2(1.0, 0.45), Vector2(0, 0.35)])
	B.part(b, B.mesh("pb_bowl", func(): return Kit.lathe(bowl, 20, 0.05, 3)), ctx.main, Vector3(0, stem, 0))
	B.part(b, B.mesh("pb_fill", func(): return Kit.ellipsoid(Vector3(1.3, 0.04, 1.3), Callable(), 1.0)),
			B.sac(ctx.glow, Color(0.85, 0.55, 0.1), 0.5), Vector3(0, stem + 0.78, 0))
	if not ctx.neutral:
		B.banner(r, b, Vector3(1.3, 0, -1.0), ctx.team)


## Camp: a stake palisade around a hide tent and a fire glow (merc camps).
static func camp(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	A._base(b, ctx, 1.9, 0.15)
	B.palisade(b, 1.75, 16, 1.2, PI * 1.5, ctx.seed)
	var hide := B.Mat.matte(Color(0.45, 0.32, 0.22), {"mottling": 0.45, "rim": 0.3, "roughness": 0.8})
	B.part(b, B.mesh("pb_tent", func(): return Kit.lathe(PackedVector2Array([Vector2(1.0, 0), Vector2(0.6, 0.9),
			Vector2(0.1, 1.7), Vector2(0, 1.75)]), 7, 0.08, 2)), hide, Vector3(0.3, 0, 0.4))
	B.entrance(b, Vector3(0.3, 0.02, -0.35), 0.0, 0.35, 0.5, null, ctx.trim)
	var fire := B.gem(r, b, Vector3(-0.6, 0.2, -0.6), 0.18, B.glow(ctx.glow, 2.4))
	fire.name = "Campfire"
	B.light(b, ctx.glow, 1.0, 3.5, Vector3(-0.6, 0.6, -0.6))
