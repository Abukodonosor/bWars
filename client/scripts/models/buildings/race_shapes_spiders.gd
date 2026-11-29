## Spider building shapes (docs/building_identity.md): silk strands, bone
## pegs, basalt bases and violet glow; tall, thin and light, every one tied
## to the ground by guy lines. Same contract as procedural_shapes_a.gd.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")
const A := preload("res://scripts/models/buildings/procedural_shapes_a.gd")

const SHAPES := ["spi_mast", "spi_crucible", "spi_cocoon_ward", "spi_siege_frame", "spi_larder", "spi_snare"]
const VIOLET := Color("9b7bff")


static func _basalt_pad(b: Node3D, ctx: Dictionary, r0: float) -> void:
	var prof := PackedVector2Array([Vector2(r0, 0), Vector2(r0 * 0.9, 0.22), Vector2(0, 0.26)])
	B.part(b, B.mesh("spi_pad_%s_%s" % [r0, ctx.seed], func(): return Kit.lathe(prof, 7, 0.12, ctx.seed)), B.basalt(),
			Vector3.ZERO)


## Guy lines from `top` down to bone pegs on a ring.
static func _guys(b: Node3D, top: Vector3, ring: float, count: int, phase := 0.0) -> void:
	for i in count:
		var a := float(i) / count * TAU + phase
		var peg := Vector3(cos(a) * ring, 0.0, sin(a) * ring)
		B.horn(b, peg, -a, 0.35, 0.05, B.bone())
		B.strand(b, top, peg + Vector3(0, 0.3, 0), 0.08)


## Web mast: a bone pole with an orb web; opts.h sets the height (the Web
## Spire is tall and fanged, the Web Hub short with many strands).
static func spi_mast(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	var h := float(ctx.opts.get("h", 3.8))
	_basalt_pad(b, ctx, 0.9)
	var top := Vector3(0, h, 0)
	B.part(b, B.mesh("spi_pole_%s" % h, func(): return Kit.tube(PackedVector3Array([Vector3(0, 0.2, 0),
			Vector3(0.05, h * 0.5, 0), top]), PackedFloat32Array([0.12, 0.08, 0.05]), 7)), B.bone(), Vector3.ZERO)
	B.orb_web(b, Vector3(0, h * 0.62, -0.05), h * 0.28)
	_guys(b, top - Vector3(0, 0.1, 0), 1.6, int(ctx.opts.get("guys", 4)), 0.4)
	if h > 3.0:
		for i in 3:
			var a := float(i) / 3.0 * TAU
			B.horn(b, top + Vector3(cos(a), -0.6, sin(a)) * 0.2, -a, 0.6, 0.06, B.bone(), 1.3)
	B.gem(r, b, top + Vector3(0, 0.1, 0), 0.15, B.glow(ctx.glow, 2.0), float(ctx.seed))
	B.light(b, ctx.glow, 0.6, 3.5, top)


## Silk Crucible: a basalt bowl on bone legs, a violet brew inside, a cone
## of silk sheeting rising over it.
static func spi_crucible(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	_basalt_pad(b, ctx, 1.3)
	var bowl := PackedVector2Array([Vector2(0.2, 1.2), Vector2(0.95, 1.4), Vector2(1.05, 1.9), Vector2(0.9, 1.95)])
	B.part(b, B.mesh("spi_bowl", func(): return Kit.lathe(bowl, 8, 0.1, 3)), B.basalt(), Vector3.ZERO)
	for i in 4:
		var a := float(i) / 4.0 * TAU + 0.4
		B.part(b, B.mesh("spi_cleg_%d" % i, func(): return Kit.tube(PackedVector3Array([Vector3(cos(a), 0.2, sin(a)) * 1.1,
				Vector3(cos(a) * 0.7, 1.3, sin(a) * 0.7)]), PackedFloat32Array([0.06, 0.09]), 6)), B.bone(), Vector3.ZERO)
	B.part(b, B.mesh("spi_brew", func(): return Kit.ellipsoid(Vector3(0.85, 0.05, 0.85))), B.glow(ctx.glow, 1.8),
			Vector3(0, 1.85, 0))
	B.part(b, B.mesh("spi_sheet_c", func(): return B.web_sheet(0.9, 1.95, 0.1, 4.2, 10)), B.silk_sheet(), Vector3.ZERO)
	B.gem(r, b, Vector3(0, 4.25, 0), 0.18, B.glow(VIOLET, 2.2))
	B.light(b, ctx.glow, 0.9, 4.0, Vector3(0, 2.2, 0))


## Cocoon ward: three big healing cocoons hung from a bone tripod.
static func spi_cocoon_ward(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	_basalt_pad(b, ctx, 1.2)
	var top := Vector3(0, 2.8, 0)
	for i in 3:
		var a := float(i) / 3.0 * TAU
		var foot := Vector3(cos(a), 0.2, sin(a)) * 1.2
		B.part(b, B.mesh("spi_tri_%d" % i, func(): return Kit.tube(PackedVector3Array([foot, top]),
				PackedFloat32Array([0.08, 0.05]), 6)), B.bone(), Vector3.ZERO)
		var at := Vector3(cos(a + PI / 3), 0.6, sin(a + PI / 3)) * 0.55 + Vector3(0, 0.6, 0)
		B.cocoon(b, at, 0.28, 0.5, B.sac(ctx.glow, Color(0.9, 0.9, 1.0), 0.6), top)
	B.gem(r, b, top, 0.12, B.glow(ctx.glow, 1.6))


## Siege frame: a basalt sled under a tall bone A-frame strung with a
## sling of silk.
static func spi_siege_frame(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	B.part(b, B.mesh("spi_sled", func(): return Kit.ellipsoid(Vector3(1.5, 0.3, 1.0))), B.basalt(), Vector3(0, 0.2, 0))
	for side: float in [-1.0, 1.0]:
		var top := Vector3(side * 0.3, 3.0, 0.2)
		for f: float in [-1.0, 1.0]:
			B.part(b, B.mesh("spi_fr_%s_%s" % [side, f], func(): return Kit.tube(PackedVector3Array(
					[Vector3(side * 1.2, 0.4, f * 0.7), top]), PackedFloat32Array([0.08, 0.05]), 6)), B.bone(), Vector3.ZERO)
	B.strand(b, Vector3(-0.3, 2.9, 0.2), Vector3(0.3, 2.9, 0.2), 0.9, 0.03)
	B.cocoon(b, Vector3(0, 1.8, 0.2), 0.25, 0.3, B.sac(ctx.glow, Color(0.3, 0.3, 0.35)))
	_guys(b, Vector3(0, 2.8, 0.2), 1.9, 3, 1.0)


## Web Larder: a wide sagging catch web on four bone posts, wrapped prey.
static func spi_larder(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	var rng := A._rng(ctx)
	var corners: Array[Vector3] = []
	for i in 4:
		var a := float(i) / 4.0 * TAU + PI / 4
		var c := Vector3(cos(a) * 1.5, 1.6, sin(a) * 1.5)
		corners.append(c)
		B.part(b, B.mesh("spi_post_%d" % i, func(): return Kit.tube(PackedVector3Array([Vector3(c.x, 0, c.z), c]),
				PackedFloat32Array([0.07, 0.05]), 6)), B.bone(), Vector3.ZERO)
	B.part(b, B.mesh("spi_catch", func(): return B.web_sheet(0.05, 0.9, 1.9, 1.6, 12)), B.silk_sheet(), Vector3.ZERO)
	for i in 4:
		B.strand(b, corners[i], corners[(i + 1) % 4], 0.25)
	for i in 4:
		var at := Vector3(rng.randf_range(-0.8, 0.8), 0.7, rng.randf_range(-0.8, 0.8))
		B.cocoon(b, at, 0.16, 0.3, B.silk(), at + Vector3(0, 0.6, 0))
	B.gem(r, b, Vector3(0, 0.95, 0), 0.1, B.glow(ctx.glow, 1.4))


## Snare Line: a row of bone pegs with sticky strands strung low between.
static func spi_snare(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	var pegs: Array[Vector3] = []
	for i in 4:
		var p := Vector3(-1.2 + i * 0.8, 0, 0.1 * float((ctx.seed + i) % 3 - 1))
		pegs.append(p)
		B.horn(b, p, 0.0, 0.7, 0.07, B.bone())
	for i in 3:
		for y: float in [0.25, 0.5]:
			B.strand(b, pegs[i] + Vector3(0, y, 0), pegs[i + 1] + Vector3(0, y, 0), 0.06, 0.02)
	B.part(b, B.mesh("spi_dew", func(): return Kit.ellipsoid(Vector3(0.05, 0.05, 0.05))), B.glow(ctx.glow, 2.0),
			Vector3(0, 0.45, 0))
