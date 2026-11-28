## Wasp building shapes (docs/building_identity.md): grey paper comb in hex
## cells, yellow and black bands, amber glow; light, layered and often
## hung from a paper stalk. Variants come from the spec row's opts. Same
## contract as procedural_shapes_a.gd.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")
const A := preload("res://scripts/models/buildings/procedural_shapes_a.gd")

const SHAPES := ["wsp_nest", "wsp_comb", "wsp_cup", "wsp_kiln", "wsp_wall", "wsp_turret", "wsp_spire"]
const YELLOW := Color(0.95, 0.75, 0.1)
const BLACK := Color(0.08, 0.07, 0.06)


static func _band(dark: bool) -> Material:
	return B.Mat.matte(BLACK if dark else YELLOW, {"roughness": 0.6, "mottling": 0.2, "rim": 0.25})


## Stacked paper layers (a lathe each) with alternating yellow/black bands.
static func _layers(b: Node3D, ctx: Dictionary, r0: float, h: float, n: int, y0 := 0.0) -> void:
	for i in n:
		var t := float(i) / n
		var rr := r0 * (1.0 - 0.55 * t * t)
		var prof := PackedVector2Array([Vector2(rr, 0), Vector2(rr * 1.04, h / n * 0.6), Vector2(rr * 0.92, h / n)])
		B.part(b, B.mesh("wsp_layer_%s_%s_%d" % [r0, h, i], func(): return Kit.lathe(prof, 18, 0.05, i)), ctx.main,
				Vector3(0, y0 + h * t, 0))
		if i % 2 == 1:
			B.part(b, B.mesh("wsp_bandr_%s_%d" % [r0, i], func(): return B._ring_xz(rr * 1.02, 0.04)), _band(i % 4 == 1),
					Vector3(0, y0 + h * t + h / n * 0.5, 0))


## Paper Nest: a tall paper envelope with many bands, a comb skirt and a
## round door low on the front.
static func wsp_nest(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	_layers(b, ctx, 1.8, 3.6, 9)
	B.comb(b, Vector3(0, 0, 0), 3, 0.32, 0.4, ctx.main, B.glow(ctx.glow, 0.8))
	B.entrance(b, Vector3(0, 0.4, -1.75), 0.0, 0.55, 0.55, ctx.team, _band(true))
	B.gem(r, b, Vector3(0, 3.75, 0), 0.22, B.glow(ctx.glow, 2.0))
	B.light(b, ctx.glow, 0.8, 4.5, Vector3(0, 2.0, -1.5))


## Comb cluster: opts.rings hex rings, opts.tiers stacked combs, opts.hang
## hangs it from a paper stalk on a post, opts.sacs amber brood cells,
## opts.horns team stingers, opts.rack a stinger rack, opts.pool nectar. Every comb building is one variant of it.
static func wsp_comb(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	var rings := int(ctx.opts.get("rings", 2))
	var tiers := int(ctx.opts.get("tiers", 1))
	var cell := 0.3 + 0.02 * float(ctx.seed % 3)
	var hang: bool = ctx.opts.get("hang", false)
	var y0 := 1.4 if hang else 0.0
	if hang:
		B.part(b, B.mesh("wsp_post", func(): return Kit.tube(PackedVector3Array([Vector3(1.4, 0, 0), Vector3(1.3, 2.6, 0),
				Vector3(0, 2.9, 0)]), PackedFloat32Array([0.12, 0.09, 0.07]), 7)), B.wood(), Vector3.ZERO)
		B.part(b, B.mesh("wsp_stalk", func(): return Kit.tube(PackedVector3Array([Vector3(0, 2.9, 0), Vector3(0, y0 + 0.5 * tiers, 0)]),
				PackedFloat32Array([0.06, 0.08]), 6)), ctx.main, Vector3.ZERO)
	for t in tiers:
		var at := Vector3(0, y0 + t * 0.5, 0)
		B.comb(b, at, rings - (1 if t > 0 and rings > 1 else 0), cell, 0.42, ctx.main,
				B.glow(ctx.glow, 0.8) if t == tiers - 1 else null)
		B.part(b, B.mesh("wsp_tier_band_%d" % rings, func(): return B._ring_xz(cell * (rings + 0.6) * 1.7, 0.04)),
				_band(t % 2 == 0), at + Vector3(0, 0.05, 0))
	for i in int(ctx.opts.get("sacs", 0)):
		var a := float(i) / 6.0 * TAU
		B.part(b, B.mesh("wsp_sac", func(): return Kit.ellipsoid(Vector3(0.16, 0.22, 0.16))), B.sac(ctx.glow, YELLOW),
				Vector3(cos(a), 0, sin(a)) * cell * rings * 1.5 + Vector3(0, y0 + tiers * 0.5, 0))
	for i in int(ctx.opts.get("horns", 0)):
		var a := float(i) / 4.0 * TAU + 0.4
		B.horn(b, Vector3(cos(a), 0, sin(a)) * cell * rings * 1.8, -a, 0.9, 0.08, _band(true), 1.3)
	if ctx.opts.get("rack", false):
		# Armoury: a paper frame racked with spare black stingers.
		for i in 5:
			B.horn(b, Vector3(-1.0 + i * 0.5, 0.2, -1.3), PI * 0.5, 0.7, 0.05, _band(true), 1.6)
		B.part(b, B.mesh("wsp_rack", func(): return Kit.ellipsoid(Vector3(1.3, 0.05, 0.08))), B.wood(), Vector3(0, 0.6, -1.3))
	if ctx.opts.get("pool", false):
		B.part(b, B.mesh("wsp_pool", func(): return Kit.ellipsoid(Vector3(0.7, 0.04, 0.7))), B.glow(YELLOW, 1.0),
				Vector3(0, y0 + tiers * 0.42 + 0.05, 0))
	B.gem(r, b, Vector3(0, y0 + tiers * 0.5 + 0.2, 0), 0.14, B.glow(ctx.glow, 1.8))


## Nectar cup: an open paper cup brimming with amber nectar.
static func wsp_cup(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	var prof := PackedVector2Array([Vector2(0.5, 0), Vector2(1.2, 0.5), Vector2(1.45, 1.1), Vector2(1.35, 1.15)])
	B.part(b, B.mesh("wsp_cup", func(): return Kit.lathe(prof, 6, 0.05, 2)), ctx.main, Vector3.ZERO)
	B.part(b, B.mesh("wsp_cup_band", func(): return B._ring_xz(1.3, 0.05)), _band(true), Vector3(0, 0.75, 0))
	B.part(b, B.mesh("wsp_nectar", func(): return Kit.ellipsoid(Vector3(1.3, 0.05, 1.3))), B.glow(ctx.glow, 1.2),
			Vector3(0, 1.05, 0))
	B.light(b, ctx.glow, 0.6, 3.5, Vector3(0, 1.3, 0))


## Mud Kiln: a cluster of round mud pots (potter wasps) around a kiln mouth.
static func wsp_kiln(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	var rng := A._rng(ctx)
	var mud := B.Mat.matte(Color(0.42, 0.3, 0.2), {"roughness": 0.9, "mottling": 0.5, "pitting": 0.4, "pit_scale": 22.0})
	B.part(b, B.mesh("wsp_kiln", func(): return Kit.lathe(PackedVector2Array([Vector2(1.0, 0), Vector2(1.1, 0.8),
			Vector2(0.5, 1.6), Vector2(0.35, 1.7)]), 14, 0.15, 4)), mud, Vector3.ZERO)
	for i in 5:
		var a := float(i) / 5.0 * TAU + rng.randf() * 0.3
		var s := rng.randf_range(0.3, 0.45)
		B.part(b, B.mesh("wsp_pot", func(): return Kit.lathe(PackedVector2Array([Vector2(0.6, 0), Vector2(1.0, 0.6),
				Vector2(0.3, 1.15), Vector2(0.25, 1.3)]), 12, 0.05, 5)), mud, Vector3(cos(a), 0, sin(a)) * 1.45,
				Basis.from_scale(Vector3.ONE * s))
	B.entrance(b, Vector3(0, 0, -1.0), 0.0, 0.4, 0.45, ctx.team, _band(true))
	B.gem(r, b, Vector3(0, 1.75, 0), 0.18, B.glow(ctx.glow, 2.2))


## Paper Wall: three overlapping paper scales in a row, banded.
static func wsp_wall(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	for i in 3:
		var m := B.part(b, B.mesh("wsp_scale", func(): return Kit.ellipsoid(Vector3(0.62, 0.8, 0.14))), ctx.main,
				Vector3(-0.9 + i * 0.9, 0.7, 0.08 * float(i % 2)))
		m.rotate_object_local(Vector3.RIGHT, -0.12)
		B.part(b, B.mesh("wsp_scale_band", func(): return Kit.ellipsoid(Vector3(0.6, 0.06, 0.16))), _band(i == 1),
				Vector3(-0.9 + i * 0.9, 0.55, 0.08 * float(i % 2)))


## Sting Turret: a banded paper cone with a black stinger aimed out.
static func wsp_turret(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	_layers(b, ctx, 1.0, 2.2, 5)
	B.horn(b, Vector3(0, 2.0, -0.2), 0.0, 1.0, 0.1, _band(true), 1.0)
	B.gem(r, b, Vector3(0, 2.35, 0), 0.16, B.glow(ctx.glow, 2.4))


## Paper spire: a slim twisted paper spire; opts.h height (Paper Spire tall,
## Metamorph Comb crowned with a comb head when opts.head).
static func wsp_spire(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	var h := float(ctx.opts.get("h", 4.2))
	B.spire(b, "wsp_%s_%s" % [h, ctx.seed], h, 0.7, ctx.main, 2.4, ctx.seed)
	for i in 4:
		B.part(b, B.mesh("wsp_sp_band_%d_%s" % [i, h], func(): return B._ring_xz(0.62 - i * 0.12, 0.04)), _band(i % 2 == 0),
				Vector3(0, h * (0.15 + i * 0.18), 0))
	if ctx.opts.get("head", false):
		B.comb(b, Vector3(0, h * 0.8, 0), 2, 0.22, 0.3, ctx.main, B.glow(ctx.glow, 1.0))
	B.gem(r, b, Vector3(0, h + 0.15, 0), 0.2, B.glow(ctx.glow, 2.0))
	B.light(b, ctx.glow, 0.7, 4.0, Vector3(0, h, 0))
