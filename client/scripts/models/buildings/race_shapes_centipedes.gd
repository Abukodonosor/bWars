## Centipede building shapes (docs/building_identity.md): dark pits sunk in
## the soil, ribbed chitin hatches, rusted plates and green bioluminescence;
## low to the ground, most of the building is underground. Same contract
## as procedural_shapes_a.gd.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")
const A := preload("res://scripts/models/buildings/procedural_shapes_a.gd")
const C := preload("res://scripts/models/buildings/centipede_kit.gd")

const SHAPES := ["cen_pit", "cen_molt_tower", "cen_mortar", "cen_palisade"]
const RUST := Color(0.42, 0.2, 0.09)


static func _rust() -> Material:
	return B.Mat.matte(RUST, {"roughness": 0.75, "mottling": 0.5, "pitting": 0.45, "pit_scale": 28.0, "rim": 0.2})


## A pit: a low soil rim around a dark (or glowing) hole, with ribbed hatch
## plates folded back around it.
static func _pit(b: Node3D, ctx: Dictionary, r0: float, ribs: int, fill: Material) -> void:
	var rim := PackedVector2Array([Vector2(r0 + 0.5, 0), Vector2(r0 + 0.2, 0.35), Vector2(r0, 0.3), Vector2(r0 * 0.9, 0.05)])
	B.mound(b, "cen_rim_%s_%s" % [r0, ctx.seed], rim, C.mulch(), 0.15, ctx.seed)
	B.part(b, B.mesh("cen_hole_%s" % r0, func(): return Kit.ellipsoid(Vector3(r0 * 0.92, 0.03, r0 * 0.92))), fill,
			Vector3(0, 0.07, 0))
	for i in ribs:
		var a := float(i) / ribs * TAU
		var plate := B.part(b, B.mesh("cen_rib_%s" % r0, func(): return Kit.ellipsoid(Vector3(0.16, 0.05, r0 * 0.4))),
				C.ring(), Vector3(cos(a), 0, sin(a)) * (r0 + 0.15) + Vector3(0, 0.38, 0), Basis(Vector3.UP, -a + PI * 0.5))
		plate.rotate_object_local(Vector3.RIGHT, 0.5)


## Pit variants: opts.r size, opts.ribs hatch plates, opts.pool glowing water
## (Symbiont Bath, Glowworm Spring with hanging glowworms), opts.lid a
## half-open ribbed lid (Burrow Hatch).
static func cen_pit(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	var rng := A._rng(ctx)
	var r0 := float(ctx.opts.get("r", 1.1))
	var pool: bool = ctx.opts.get("pool", false)
	_pit(b, ctx, r0, int(ctx.opts.get("ribs", 8)), B.glow(ctx.glow, 0.9) if pool else B.hole())
	if ctx.opts.get("lid", false):
		var lid := B.part(b, B.mesh("cen_lid", func(): return Kit.ellipsoid(Vector3(r0 * 0.9, 0.08, r0 * 0.9))), C.ring(),
				Vector3(0, 0.45, r0 * 0.55))
		lid.rotate_object_local(Vector3.RIGHT, -1.0)
		B.part(b, B.mesh("cen_lid_band", func(): return B._ring_xz(r0 * 0.7, 0.04)), C.band(ctx.team), Vector3(0, 0.36, 0))
	for i in int(ctx.opts.get("worms", 0)):
		var a := rng.randf() * TAU
		var top := Vector3(cos(a) * r0 * 0.7, 1.2, sin(a) * r0 * 0.7)
		B.strand(b, top, top - Vector3(0, 0.7, 0), 0.0, 0.012)
		B.part(b, B.mesh("cen_worm", func(): return Kit.ellipsoid(Vector3(0.04, 0.09, 0.04))), B.glow(ctx.glow, 2.2),
				top - Vector3(0, 0.75, 0))
	if ctx.opts.get("worms", 0) > 0:
		C.arch(b, Vector3.ZERO, 0.0, r0 + 0.1, 1.3, 0.12, 7, ctx.team)
	C.fungus_tuft(b, Vector3(r0 + 0.3, 0.1, 0.2), 3, 0.35, ctx.seed, ctx.glow)
	B.light(b, ctx.glow, 0.7 if pool else 0.4, 3.5, Vector3(0, 0.6, 0))


## Molt Tower: a pit with a stack of shed, rusted body rings rising out of
## it, the top ring split open and glowing.
static func cen_molt_tower(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	_pit(b, ctx, 1.2, 10, B.hole())
	for i in 7:
		var y := 0.4 + i * 0.48
		var s := 0.95 - i * 0.07
		B.part(b, B.mesh("cen_molt_ring", func(): return Kit.ellipsoid(Vector3(0.7, 0.22, 0.6))),
				_rust() if i % 2 == 0 else C.ring(), Vector3(0.08 * sin(i * 1.3), y, 0.06 * cos(i * 1.1)),
				Basis(Vector3.UP, i * 0.25).scaled(Vector3.ONE * s))
	C.husk(b, Vector3(0.9, 0.3, 0.6), 0.6, 0.9, 0.3)
	B.gem(r, b, Vector3(0, 3.95, 0), 0.22, B.glow(ctx.glow, 2.2), float(ctx.seed))
	B.light(b, ctx.glow, 0.8, 4.0, Vector3(0, 3.6, 0))


## Mortar Warren: a deep pit with a ribbed, rusted barrel angled up out of
## it and venom glowing at the muzzle.
static func cen_mortar(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	_pit(b, ctx, 1.35, 12, B.hole())
	var base := Vector3(0, 0.1, 0.3)
	var muzzle := Vector3(0, 2.2, -0.9)
	B.part(b, B.mesh("cen_barrel", func(): return Kit.tube(PackedVector3Array([base, base.lerp(muzzle, 0.5), muzzle]),
			PackedFloat32Array([0.45, 0.36, 0.32]), 12)), _rust(), Vector3.ZERO)
	for i in 4:
		var at := base.lerp(muzzle, 0.2 + i * 0.2)
		B.part(b, B.mesh("cen_barrel_rib", func(): return B._ring_xz(0.4, 0.05)), C.ring(), at,
				Basis(Vector3.RIGHT, -0.85))
	B.gem(r, b, muzzle + Vector3(0, 0.05, -0.05), 0.2, B.glow(C.VENOM, 2.4))
	B.light(b, C.VENOM, 0.8, 4.0, muzzle)


## Chitin Palisade: overlapping rusted shell plates stuck edge-up in soil.
static func cen_palisade(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	for i in 5:
		var x := -1.2 + i * 0.6
		var p := B.part(b, B.mesh("cen_plate", func(): return Kit.ellipsoid(Vector3(0.38, 0.75, 0.08))),
				_rust() if i % 2 == 0 else C.ring(), Vector3(x, 0.6, 0.06 * float(i % 2)))
		p.rotate_object_local(Vector3.FORWARD, 0.15 * float(i - 2))
	B.part(b, B.mesh("cen_pal_band", func(): return Kit.ellipsoid(Vector3(1.5, 0.05, 0.12))), C.band(ctx.team),
			Vector3(0, 0.5, -0.05))
	C.fungus_tuft(b, Vector3(0.9, 0.0, -0.3), 2, 0.25, ctx.seed, C.BIO)
