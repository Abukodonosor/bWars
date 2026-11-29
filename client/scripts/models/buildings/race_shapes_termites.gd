## Termite building shapes (docs/building_identity.md): pale clay and mud,
## ventilation chimneys, rust bands and ivory bone trim; heavy, wide and
## tall. Cathedral levels stack on procedural_shapes_termites.cathedral.
## Variants come from the spec row's opts. Same contract as part A.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")
const A := preload("res://scripts/models/buildings/procedural_shapes_a.gd")
const T := preload("res://scripts/models/buildings/procedural_shapes_termites.gd")

const SHAPES := ["ter_cathedral_level", "ter_dome", "ter_stack", "ter_blade", "ter_gallery", "ter_turret"]
const RUST := Color(0.48, 0.22, 0.1)


static func _rust() -> Material:
	return B.Mat.matte(RUST, {"roughness": 0.7, "mottling": 0.5, "pitting": 0.4, "pit_scale": 30.0, "rim": 0.2})


static func _clay(b: Node3D, ctx: Dictionary, prof: PackedVector2Array, key: String) -> void:
	B.mound(b, "%s_%s" % [key, ctx.seed], prof, ctx.main, 0.14, ctx.seed)


## A clay chimney with a dark vent mouth.
static func _chimney(b: Node3D, at: Vector3, h: float, r0: float, mat: Material) -> void:
	B.part(b, B.mesh("ter_ch_%s_%s" % [h, r0], func(): return Kit.tube(PackedVector3Array([Vector3.ZERO,
			Vector3(0.03, h * 0.6, 0), Vector3(0, h, 0)]), PackedFloat32Array([r0, r0 * 0.75, r0 * 0.6]), 9)), mat, at)
	B.part(b, B.mesh("ter_vent_%s" % r0, func(): return Kit.ellipsoid(Vector3(r0 * 0.5, 0.03, r0 * 0.5))), B.hole(),
			at + Vector3(0, h, 0))


## Cathedral Nave (opts.level 2) and Crown (3): the base mound plus a ring
## of upper chimneys per level and a rust crown band.
static func ter_cathedral_level(r: Node3D, ctx: Dictionary) -> void:
	T.cathedral(r, ctx)
	var b: Node3D = r.body
	var level := int(ctx.opts.get("level", 2))
	for l in range(2, level + 1):
		var n := 4 + l
		for i in n:
			var a := float(i) / n * TAU + l * 0.3
			_chimney(b, Vector3(cos(a), 0, sin(a)) * (1.5 - l * 0.25) + Vector3(0, 0.8 * l, 0), 1.4 + l * 0.4, 0.2, ctx.trim)
		B.part(b, B.mesh("ter_band_%d" % l, func(): return B._ring_xz(1.25 - l * 0.2, 0.08)), _rust(), Vector3(0, 0.9 * l, 0))
	B.gem(r, b, Vector3(0, 5.4 + level * 0.3, 0), 0.2 + level * 0.04, B.glow(ctx.glow, 2.0))


## Dome chambers: opts.bulges side cells, opts.sacs glowing brood sacs,
## opts.h height (Clay Chamber low, Royal Cell tall, Nursery and Cocoon
## Chamber lined with sacs).
static func ter_dome(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	var rng := A._rng(ctx)
	var h := float(ctx.opts.get("h", 1.8))
	_clay(b, ctx, PackedVector2Array([Vector2(1.85, 0), Vector2(1.7, h * 0.4), Vector2(1.1, h * 0.85), Vector2(0, h)]), "ter_dm")
	for i in int(ctx.opts.get("bulges", 3)):
		var a := float(i) / 3.0 * TAU + rng.randf() * 0.5
		var s := rng.randf_range(0.5, 0.75)
		B.part(b, B.mesh("ter_bulge", func(): return Kit.ellipsoid(Vector3(1, 0.8, 1))), ctx.main,
				Vector3(cos(a), 0.3, sin(a)) * 1.5, Basis.from_scale(Vector3.ONE * s))
	for i in int(ctx.opts.get("sacs", 0)):
		var a := float(i) / 5.0 * TAU
		B.part(b, B.mesh("ter_sac", func(): return Kit.ellipsoid(Vector3(0.22, 0.3, 0.18))), B.sac(ctx.glow, Color(0.9, 0.85, 0.7)),
				Vector3(cos(a) * 1.55, h * 0.35, sin(a) * 1.55))
	for i in int(ctx.opts.get("cocoons", 0)):
		var a := float(i) / 4.0 * TAU + 0.6
		B.cocoon(b, Vector3(cos(a) * 1.9, 0.3, sin(a) * 1.9), 0.18, 0.42, B.bone())
	_chimney(b, Vector3(0.3, h * 0.8, 0.2), 0.9, 0.18, ctx.trim)
	B.part(b, B.mesh("ter_dm_band", func(): return B._ring_xz(1.6, 0.07)), _rust(), Vector3(0, h * 0.3, 0))
	B.entrance(b, Vector3(0, 0, -1.8), 0.0, 0.6, 0.6, ctx.team, B.bone())
	B.light(b, ctx.glow, 0.6, 3.5, Vector3(0, h, -1.0))


## Chimney stacks: opts.n chimneys around a clay plinth (Ventilation Shaft
## many and tall, Acid Vault a glowing tank, Metamorph Kiln one fat kiln).
static func ter_stack(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	_clay(b, ctx, PackedVector2Array([Vector2(1.5, 0), Vector2(1.35, 0.8), Vector2(0, 0.9)]), "ter_st")
	var n := int(ctx.opts.get("n", 3))
	var h := float(ctx.opts.get("h", 2.6))
	for i in n:
		var a := float(i) / n * TAU
		var d := 0.0 if n == 1 else 0.75
		_chimney(b, Vector3(cos(a) * d, 0.8, sin(a) * d), h * (1.0 if i == 0 else 0.8), 0.55 if n == 1 else 0.28, ctx.main)
		B.part(b, B.mesh("ter_st_band_%s" % n, func(): return B._ring_xz(0.5 if n == 1 else 0.24, 0.05)), _rust(),
				Vector3(cos(a) * d, 0.8 + h * 0.5, sin(a) * d))
	B.gem(r, b, Vector3(0, 0.8 + h + 0.2, 0), 0.22, B.glow(ctx.glow, 2.0))
	B.light(b, ctx.glow, 0.7, 4.0, Vector3(0, h, 0))


## Blade: a flat, north-south magnetic-mound wall (Saliva Spire tall,
## Nuptial Spire slotted with flight holes).
static func ter_blade(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	var h := float(ctx.opts.get("h", 4.2))
	var m := B.part(b, B.mesh("ter_blade_%s_%s" % [h, ctx.seed], func(): return Kit.lathe(PackedVector2Array([Vector2(1.4, 0),
			Vector2(1.2, h * 0.4), Vector2(0.6, h * 0.85), Vector2(0, h)]), 14, 0.2, ctx.seed)), ctx.main, Vector3.ZERO)
	m.scale = Vector3(1.0, 1.0, 0.35)
	for i in int(ctx.opts.get("slits", 0)):
		B.part(b, B.mesh("ter_slit", func(): return Kit.ellipsoid(Vector3(0.12, 0.2, 0.04))), B.hole(),
				Vector3(-0.5 + (i % 3) * 0.5, 1.0 + floori(i / 3.0) * 0.9, -0.48))
	for i in 5:
		B.horn(b, Vector3(-1.0 + i * 0.5, 0, 0.45), PI, 0.8, 0.09, B.bone())
	B.part(b, B.mesh("ter_bl_band", func(): return B._ring_xz(0.9, 0.06)), _rust(), Vector3(0, h * 0.35, 0))
	B.gem(r, b, Vector3(0, h + 0.1, 0), 0.2, B.glow(ctx.glow, 2.0))


## Long ridged gallery with arches: opts.barrel adds an acid cannon,
## opts.caps fungus caps (Fungus Farm).
static func ter_gallery(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	var body := B.part(b, B.mesh("ter_gal_%s" % ctx.seed, func(): return Kit.lathe(PackedVector2Array([Vector2(1.0, 0),
			Vector2(0.95, 0.7), Vector2(0.6, 1.3), Vector2(0, 1.45)]), 16, 0.18, ctx.seed)), ctx.main, Vector3.ZERO)
	body.scale = Vector3(1.85, 1.0, 1.2)
	for i in 3:
		B.entrance(b, Vector3(-1.1 + i * 1.1, 0, -1.15), 0.0, 0.38, 0.5, ctx.team if i == 1 else null, B.bone())
	for i in 6:
		B.horn(b, Vector3(-1.5 + i * 0.6, 0, 1.15), PI, 1.0, 0.1, ctx.trim, 1.2)
	if ctx.opts.get("barrel", false):
		var top := Vector3(0.0, 1.3, 0.0)
		B.part(b, B.mesh("ter_barrel", func(): return Kit.tube(PackedVector3Array([top, top + Vector3(0, 0.9, -0.9)]),
				PackedFloat32Array([0.3, 0.22]), 10)), _rust(), Vector3.ZERO)
		B.gem(r, b, top + Vector3(0, 0.95, -0.95), 0.18, B.glow(ctx.glow, 2.4))
	for i in int(ctx.opts.get("caps", 0)):
		var at := Vector3(-1.2 + i * 0.8, 1.0 + 0.2 * (i % 2), 0.3)
		B.part(b, B.mesh("ter_cap", func(): return Kit.ellipsoid(Vector3(0.35, 0.12, 0.35))), B.glow(ctx.glow, 1.2), at)
	B.light(b, ctx.glow, 0.6, 3.5, Vector3(0, 1.2, -1.3))


## Spine Tower: a thick clay turret bristling with bone spines.
static func ter_turret(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	_clay(b, ctx, PackedVector2Array([Vector2(1.2, 0), Vector2(0.9, 1.4), Vector2(0.75, 2.6), Vector2(0.9, 2.8),
		Vector2(0, 2.9)]), "ter_tu")
	for i in 10:
		var a := float(i) / 10.0 * TAU
		B.horn(b, Vector3(cos(a) * 0.85, 2.1 + 0.2 * (i % 2), sin(a) * 0.85), -a, 0.7, 0.07, B.bone(), 1.4)
	B.part(b, B.mesh("ter_tu_band", func(): return B._ring_xz(0.92, 0.07)), _rust(), Vector3(0, 1.2, 0))
	B.gem(r, b, Vector3(0, 3.0, 0), 0.18, B.glow(ctx.glow, 2.2))
