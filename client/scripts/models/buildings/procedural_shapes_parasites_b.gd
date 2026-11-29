## Procedural building shapes, parasite part two (docs/PARASITES.md):
## capital, altar mire, towers, healer, wall and spitter. Helpers and
## materials come from part one (procedural_shapes_parasites.gd).
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")
const Mat := preload("res://scripts/models/chitin_materials.gd")
const P := preload("res://scripts/models/buildings/procedural_shapes_parasites.gd")

const SHAPES := ["ps_engorgement_sac", "ps_mosquito_mire", "ps_molting_cyst", "ps_gland_spire", "ps_transfusion_sac",
	"ps_tissue_wall", "ps_saliva_spitter"]


## Capital: an enormous stretched blood balloon under a cracked chitin
## shield cap, veins bulging, smaller satellite cysts around its foot.
static func ps_engorgement_sac(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	var prof := PackedVector2Array([Vector2(1.4, 0), Vector2(1.9, 0.8), Vector2(1.95, 1.8), Vector2(1.5, 2.9),
		Vector2(0.6, 3.4), Vector2(0, 3.45)])
	var skin := P.skin(b, "engorge", prof, ctx, 0.12)
	skin.material_override = P.blood_sac()
	r.add_motion(skin, "pulse", 0.025, 0.6, 0.0)
	P.veins(b, "engorge", prof, 10, ctx.seed)
	B.part(b, B.mesh("ps_eng_cap", func(): return Kit.ellipsoid(Vector3(1.3, 0.4, 1.2), Callable(), 0.6, 14, 16)), ctx.trim,
			Vector3(0, 3.25, -0.2))
	for i in 6:
		var a := float(i) / 6.0 * TAU
		P.sac(r, b, Vector3(cos(a) * 1.85, 0.3, sin(a) * 1.85), Vector3(0.32, 0.3, 0.32), ctx.main, i)
	B.part(b, B.mesh("ps_eng_band", func(): return B._ring_xz(1.92, 0.08)), ctx.accent, Vector3(0, 1.5, 0))
	B.entrance(b, Vector3(0, 0, -1.6), 0.0, 0.7, 0.6, ctx.team)
	B.light(b, P.BLOOD, 1.0, 6.0, Vector3(0, 2.0, -1.8))


## Mosquito mire (altar): a stagnant pool, tall reed stalks, a hanging
## raft of glowing larvae and a proboscis spike as the hero altar.
static func ps_mosquito_mire(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	var water := Mat.matte(Color(0.12, 0.14, 0.08), {"roughness": 0.05, "clearcoat": 1.0, "translucency": 0.4, "rim": 0.4})
	B.part(b, B.mesh("ps_mire", func(): return Kit.lathe(PackedVector2Array([Vector2(1.9, 0), Vector2(1.75, 0.15),
			Vector2(0, 0.1)]), 22, 0.3, 19)), water, Vector3.ZERO)
	var rng := RandomNumberGenerator.new()
	rng.seed = ctx.seed
	for i in 9:
		var a := rng.randf() * TAU
		var d := rng.randf_range(1.0, 1.7)
		var h := rng.randf_range(1.4, 2.6)
		B.part(b, B.mesh("ps_reed_%d" % i, func(): return Kit.tube(PackedVector3Array([Vector3.ZERO, Vector3(0.05, h * 0.5, 0),
				Vector3(0.15, h, 0.05)]), PackedFloat32Array([0.05, 0.035, 0.01]), 5)), ctx.trim, Vector3(cos(a) * d, 0, sin(a) * d))
	B.part(b, B.mesh("ps_mire_spike", func(): return Kit.tube(PackedVector3Array([Vector3.ZERO, Vector3(0, 1.6, 0.1),
			Vector3(0, 3.0, -0.3)]), PackedFloat32Array([0.3, 0.14, 0.01]), 8)), ctx.main, Vector3.ZERO)
	for k in 7:
		P.sac(r, b, Vector3(cos(k * 0.9) * 0.6, 0.15, sin(k * 0.9) * 0.6), Vector3(0.06, 0.06, 0.2), B.glow(ctx.glow, 1.0), k)
	B.part(b, B.mesh("ps_mire_band", func(): return B._ring_xz(0.35, 0.05)), ctx.accent, Vector3(0, 0.8, 0.02))
	B.light(b, ctx.glow, 0.6, 4.0, Vector3(0, 1.2, 0))


## Mutation tower: a stack of shed translucent husks, each smaller and
## turned, on a ribbed tissue core.
static func ps_molting_cyst(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	var husk := Mat.matte(Color(0.88, 0.8, 0.7), {"translucency": 0.85, "roughness": 0.35, "clearcoat": 0.8, "rim": 0.5,
		"band_freq": 10.0, "band_axis": Vector3(0, 0, 1), "band_strength": 0.3})
	B.spire(b, "ps_molt_core_%s" % ctx.seed, 3.6, 0.45, ctx.main, 0.4, ctx.seed)
	for i in 4:
		var s := 1.0 - i * 0.18
		B.part(b, B.mesh("ps_husk", func(): return Kit.ellipsoid(Vector3(0.9, 0.45, 1.1), Callable(), 0.6, 14, 16)), husk,
				Vector3(0, 0.45 + i * 0.85, 0), Basis(Vector3.UP, i * 0.8).scaled(Vector3.ONE * s))
	P.sac(r, b, Vector3(0, 3.7, 0), Vector3(0.3, 0.35, 0.3), B.glow(ctx.glow, 1.4))
	B.part(b, B.mesh("ps_molt_band", func(): return B._ring_xz(0.6, 0.06)), ctx.accent, Vector3(0, 1.4, 0))


## Upgrade tower: a tall ribbed tissue tower ringed by glowing bile glands.
static func ps_gland_spire(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	var prof := PackedVector2Array([Vector2(1.0, 0), Vector2(0.75, 0.8), Vector2(0.6, 2.0), Vector2(0.45, 3.2),
		Vector2(0.15, 4.0), Vector2(0, 4.1)])
	P.skin(b, "gland", prof, ctx, 0.1)
	for i in 7:
		var y := 0.4 + i * 0.5
		B.part(b, B.mesh("ps_rib_%d" % i, func(): return B._ring_xz(B.lathe_radius(prof, y) * 1.03, 0.07)), ctx.trim,
				Vector3(0, y, 0))
	P.warts(b, prof, 9, ctx.seed, P.bile_sac(), 0.2)
	P.veins(b, "gland", prof, 4, ctx.seed)
	B.part(b, B.mesh("ps_gland_band", func(): return B._ring_xz(0.8, 0.06)), ctx.accent, Vector3(0, 0.6, 0))
	B.light(b, P.BILE, 0.6, 4.0, Vector3(0, 3.0, -0.6))


## Healer: twin blood sacs pumping through looping vessels, like a heart.
static func ps_transfusion_sac(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	P.skin(b, "transf_pad", PackedVector2Array([Vector2(1.7, 0), Vector2(1.5, 0.3), Vector2(0, 0.4)]), ctx, 0.2)
	P.sac(r, b, Vector3(-0.75, 1.2, 0.1), Vector3(0.8, 0.9, 0.8), P.blood_sac(), 0.0)
	P.sac(r, b, Vector3(0.75, 1.0, 0.2), Vector3(0.65, 0.75, 0.65), P.blood_sac(), 1.6)
	for k in 3:
		B.part(b, B.mesh("ps_vessel_%d" % k, func(): return Kit.tube(PackedVector3Array([Vector3(-0.7, 0.4 + k * 0.5, -0.5),
				Vector3(0, 1.6 + k * 0.35, -0.6), Vector3(0.7, 0.4 + k * 0.45, -0.4)]), PackedFloat32Array([0.09, 0.07, 0.09]), 6)),
				P.vein_mat(), Vector3.ZERO)
	P.spiracle(b, Vector3(0, 0.38, -1.3), PI, 0.25, ctx)
	B.part(b, B.mesh("ps_transf_band", func(): return B._ring_xz(1.45, 0.06)), ctx.accent, Vector3(0, 0.32, 0))
	B.light(b, Color(1.0, 0.3, 0.3), 0.7, 4.0, Vector3(0, 1.5, -0.8))


## Wall: three fused, ribbed tissue lobes with veins and a team band.
static func ps_tissue_wall(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	for i in 3:
		var x := (i - 1) * 0.95
		var h := 1.3 + 0.2 * float((ctx.seed + i) % 3)
		var prof := PackedVector2Array([Vector2(0.7, 0), Vector2(0.62, h * 0.5), Vector2(0.38, h * 0.92), Vector2(0, h)])
		var lobe := P.skin(b, "wall_%d" % i, prof, ctx, 0.2, Vector3(x, 0, 0))
		r.add_motion(lobe, "pulse", 0.02, 0.7, i)
		for k in 3:
			B.part(b, B.mesh("ps_wrib_%d_%d" % [i, k], func(): return B._ring_xz(B.lathe_radius(prof, 0.3 + k * h * 0.25), 0.05)),
					ctx.trim, Vector3(x, 0.3 + k * h * 0.25, 0))
	B.part(b, B.mesh("ps_wall_band", func(): return Kit.ellipsoid(Vector3(1.6, 0.06, 0.6))), ctx.accent, Vector3(0, 0.4, 0))


## Defense: a ribbed stalk ending in a mouth-like spiracle over a glowing
## saliva gland, fur tuft collar.
static func ps_saliva_spitter(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	var prof := PackedVector2Array([Vector2(0.9, 0), Vector2(0.5, 0.5), Vector2(0.35, 1.8), Vector2(0.55, 2.4),
		Vector2(0.3, 2.7), Vector2(0, 2.75)])
	P.skin(b, "spitter", prof, ctx, 0.12)
	P.fur(b, "spitter", prof, 80, ctx.seed, 0.25, 0.3, 0.7)
	P.sac(r, b, Vector3(0, 2.25, 0.1), Vector3(0.5, 0.4, 0.5), B.sac(ctx.glow, ctx.glow.darkened(0.5), 0.8))
	P.spiracle(b, Vector3(0, 2.4, -0.5), PI, 0.28, ctx)
	B.part(b, B.mesh("ps_spit_band", func(): return B._ring_xz(0.4, 0.05)), ctx.accent, Vector3(0, 1.2, 0))
	B.light(b, ctx.glow, 0.6, 3.5, Vector3(0, 2.4, -0.8))
