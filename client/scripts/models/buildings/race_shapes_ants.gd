## Ant building shapes (docs/building_identity.md): packed soil mounds,
## resin drips, plant-fibre lashing and amber glow. Same contract as
## procedural_shapes_a.gd: (Prop root, ctx from procedural_building.gd).
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")
const A := preload("res://scripts/models/buildings/procedural_shapes_a.gd")

const SHAPES := ["ant_brood_spire", "ant_flak_mound", "ant_nurse_gallery", "ant_sapper_pit", "ant_satellite_hill"]
const AMBER := Color("ffb347")


static func _soil_cone(b: Node3D, ctx: Dictionary, r0: float, h: float, key: String) -> PackedVector2Array:
	var prof := PackedVector2Array([Vector2(r0, 0), Vector2(r0 * 0.8, h * 0.3), Vector2(r0 * 0.45, h * 0.75),
		Vector2(r0 * 0.2, h), Vector2(0, h * 1.02)])
	B.mound(b, "%s_%s" % [key, ctx.seed], prof, ctx.main, 0.2, ctx.seed)
	return prof


## Resin drips running down a profile.
static func _resin(b: Node3D, ctx: Dictionary, prof: PackedVector2Array, count: int, top: float) -> void:
	var rng := A._rng(ctx)
	for i in count:
		var a := rng.randf() * TAU
		var y := rng.randf_range(top * 0.3, top * 0.9)
		var rr := B.lathe_radius(prof, y)
		B.part(b, B.mesh("ant_drip", func(): return Kit.ellipsoid(Vector3(0.09, 0.22, 0.06))), B.resin(0.6),
				Vector3(cos(a) * rr, y, sin(a) * rr), Basis(Vector3.UP, -a))


## Brood Spire: a tall soil spire wrapped in fibre bands, amber brood cells.
static func ant_brood_spire(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	var prof := _soil_cone(b, ctx, 1.45, 4.2, "ant_bs")
	for i in 3:
		var y := 0.9 + i * 1.0
		B.part(b, B.mesh("ant_band_%d_%s" % [i, ctx.seed], func(): return B._ring_xz(B.lathe_radius(prof, y) + 0.02, 0.05)), B.wood(),
				Vector3(0, y, 0))
	for i in 6:
		var a := float(i) / 6.0 * TAU
		var y := 0.6 + (i % 3) * 0.9
		var rr := B.lathe_radius(prof, y)
		B.part(b, B.mesh("ant_cell", func(): return Kit.ellipsoid(Vector3(0.18, 0.24, 0.12))), B.glow(ctx.glow, 1.4),
				Vector3(cos(a) * rr, y, sin(a) * rr), Basis(Vector3.UP, -a + PI * 0.5))
	_resin(b, ctx, prof, 5, 4.2)
	B.gem(r, b, Vector3(0, 4.4, 0), 0.24, B.glow(AMBER, 2.0), float(ctx.seed))
	B.entrance(b, Vector3(0, 0, -1.3), 0.0, 0.5, 0.55, ctx.team)
	B.light(b, ctx.glow, 0.8, 4.0, Vector3(0, 2.5, -1.0))


## Acid Flak Mound: a squat mound with three resin spouts tilted skyward.
static func ant_flak_mound(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	var prof := _soil_cone(b, ctx, 1.2, 1.4, "ant_fm")
	for i in 3:
		var a := float(i) / 3.0 * TAU + 0.3
		var base := Vector3(cos(a) * 0.4, 1.1, sin(a) * 0.4)
		var tip := base + Vector3(cos(a) * 0.35, 1.3, sin(a) * 0.35)
		B.part(b, B.mesh("ant_spout_%d" % i, func(): return Kit.tube(PackedVector3Array([base, base.lerp(tip, 0.5), tip]),
				PackedFloat32Array([0.16, 0.12, 0.1]), 8)), B.resin(0.4), Vector3.ZERO)
		B.gem(r, b, tip, 0.1, B.glow(ctx.glow, 2.2), float(i))
	_resin(b, ctx, prof, 3, 1.4)
	B.part(b, B.mesh("ant_fm_ring", func(): return B._ring_xz(0.7, 0.06)), ctx.accent, Vector3(0, 1.05, 0))


## Nurse Gallery: a low turf dome with three arched doorways and moss glow.
static func ant_nurse_gallery(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	var prof := PackedVector2Array([Vector2(1.6, 0), Vector2(1.45, 0.6), Vector2(0.9, 1.25), Vector2(0, 1.45)])
	B.mound(b, "ant_ng_%s" % ctx.seed, prof, ctx.main, 0.12, ctx.seed)
	B.thatch(b, "ant_ng_%s" % ctx.seed, prof, 50, ctx.seed, 1.1)
	for i in 3:
		var a := float(i) / 3.0 * TAU - PI * 0.5
		B.entrance(b, Vector3(cos(a), 0, sin(a)) * 1.45, -a - PI * 0.5, 0.4, 0.45, ctx.team if i == 0 else null)
		B.part(b, B.mesh("ant_moss", func(): return Kit.ellipsoid(Vector3(0.3, 0.06, 0.2))), B.glow(ctx.glow, 1.2),
				Vector3(cos(a + 0.9), 0.9, sin(a + 0.9)) * Vector3(1.0, 1.0, 1.0))
	B.light(b, ctx.glow, 0.6, 3.5, Vector3(0, 1.2, -1.2))


## Sapper Pit: an open crater with a fibre-lashed twig crane over it.
static func ant_sapper_pit(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	var rim := PackedVector2Array([Vector2(1.7, 0), Vector2(1.5, 0.5), Vector2(1.1, 0.55), Vector2(0.95, 0.1)])
	B.mound(b, "ant_sp_%s" % ctx.seed, rim, ctx.main, 0.18, ctx.seed)
	B.part(b, B.mesh("ant_sp_hole", func(): return Kit.ellipsoid(Vector3(0.95, 0.04, 0.95))), B.hole(), Vector3(0, 0.08, 0))
	var foot_a := Vector3(-1.1, 0.3, 0.6)
	var foot_b := Vector3(1.1, 0.3, 0.6)
	var top := Vector3(0, 2.6, 0.2)
	for f: Vector3 in [foot_a, foot_b]:
		B.part(b, B.mesh("ant_leg_%s" % f.x, func(): return Kit.tube(PackedVector3Array([f, top]),
				PackedFloat32Array([0.09, 0.06]), 6)), B.wood(), Vector3.ZERO)
	var arm := top + Vector3(0, -0.1, -1.4)
	B.part(b, B.mesh("ant_arm", func(): return Kit.tube(PackedVector3Array([top + Vector3(0, 0, 0.6), arm]),
			PackedFloat32Array([0.07, 0.05]), 6)), B.wood(), Vector3.ZERO)
	B.strand(b, arm, Vector3(0, 0.6, -1.4), 0.0, 0.02)
	B.part(b, B.mesh("ant_sp_load", func(): return Kit.ellipsoid(Vector3(0.3, 0.25, 0.3))), B.resin(0.5), Vector3(0, 0.5, -1.4))
	B.gem(r, b, Vector3(0, 0.2, 0), 0.2, B.glow(ctx.glow, 1.8))


## Satellite Hill: a broad, flattish soil hill with a tunnel mouth and an
## amber-lit vent on top, ringed with gathered twigs.
static func ant_satellite_hill(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	var prof := PackedVector2Array([Vector2(1.95, 0), Vector2(1.6, 0.7), Vector2(0.9, 1.5), Vector2(0.35, 1.75),
		Vector2(0, 1.8)])
	B.mound(b, "ant_sh_%s" % ctx.seed, prof, ctx.main, 0.22, ctx.seed)
	B.thatch(b, "ant_sh_%s" % ctx.seed, prof, 70, ctx.seed, 1.4)
	B.entrance(b, Vector3(0, 0, -1.8), 0.0, 0.6, 0.6, ctx.team, B.soil(true))
	B.part(b, B.mesh("ant_sh_vent", func(): return B._ring_xz(0.3, 0.08)), B.resin(0.5), Vector3(0, 1.78, 0))
	B.gem(r, b, Vector3(0, 1.85, 0), 0.16, B.glow(AMBER, 1.8))
	B.palisade(b, 2.0, 14, 0.5, PI * 1.5, ctx.seed)
	B.light(b, AMBER, 0.6, 3.5, Vector3(0, 2.0, 0))
