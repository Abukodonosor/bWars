## Procedural building shapes, parasite part one (docs/PARASITES.md):
## organic cysts grown on a host. Translucent grey-pink skin (ctx.main) over
## dark chitin (ctx.trim), raised blood veins, fur tufts, warty cysts,
## spiracles (breathing holes) and pulsing blood or bile sacs. Shared helpers
## live here; part two (procedural_shapes_parasites_b.gd) uses them. Same
## contract as parts A and B (ctx from procedural_building.gd).
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")
const Mat := preload("res://scripts/models/chitin_materials.gd")
const A := preload("res://scripts/models/buildings/procedural_shapes_a.gd")

const SHAPES := ["ps_host_mound", "ps_egg_clutch", "ps_blood_pool", "ps_tick_nursery", "ps_louse_warren", "ps_flea_pit",
	"ps_leech_bog", "ps_bile_cyst"]
const BLOOD := Color(0.95, 0.1, 0.08)
const BILE := Color(0.78, 0.95, 0.22)


# --- materials and helpers (shared with part two) ---

static func blood_sac() -> Material:
	return B.sac(BLOOD, Color(0.4, 0.03, 0.04), 0.7)


static func bile_sac() -> Material:
	return B.sac(BILE, Color(0.36, 0.42, 0.08), 0.6)


static func fur_mat() -> Material:
	return Mat.matte(Color(0.24, 0.18, 0.16), {"roughness": 0.9, "mottling": 0.4, "rim": 0.35})


static func vein_mat() -> Material:
	return B.glow(Color(0.62, 0.05, 0.06), 0.45)


## Skin lathe at `pos`.
static func skin(b: Node3D, key: String, prof: PackedVector2Array, ctx: Dictionary, noise := 0.25,
		pos := Vector3.ZERO) -> MeshInstance3D:
	return B.part(b, B.mesh("ps_%s_%s" % [key, ctx.seed], func(): return Kit.lathe(prof, 22, noise, ctx.seed)), ctx.main, pos)


## Raised veins climbing a lathe surface, wiggling as they go.
static func veins(b: Node3D, key: String, prof: PackedVector2Array, n: int, seed: int, pos := Vector3.ZERO) -> void:
	var top: float = prof[prof.size() - 1].y
	B.part(b, B.mesh("ps_veins_%s_%d" % [key, seed], func():
		var rng := RandomNumberGenerator.new()
		rng.seed = seed
		var parts := []
		for i in n:
			var a := float(i) / n * TAU + rng.randf() * 0.4
			var pts := PackedVector3Array()
			var rs := PackedFloat32Array()
			for k in 7:
				var y := lerpf(0.05, top * 0.85, k / 6.0)
				var aa := a + sin(k * 1.3 + i) * 0.18
				var rr := B.lathe_radius(prof, y) * 1.01
				pts.append(Vector3(cos(aa) * rr, y, sin(aa) * rr))
				rs.append(lerpf(0.05, 0.015, k / 6.0))
			parts.append([Kit.tube(pts, rs, 5)])
		return Kit.merge(parts)), vein_mat(), pos)


## Fur tufts on a lathe surface between heights y0 and y1.
static func fur(b: Node3D, key: String, prof: PackedVector2Array, n: int, seed: int, length: float, y0: float,
		y1: float, pos := Vector3.ZERO) -> void:
	B.part(b, B.mesh("ps_fur_%s_%d" % [key, seed], func():
		var rng := RandomNumberGenerator.new()
		rng.seed = seed
		var roots := PackedVector3Array()
		var dirs := PackedVector3Array()
		for i in n:
			var a := rng.randf() * TAU
			var y := rng.randf_range(y0, y1)
			var rr := B.lathe_radius(prof, y)
			roots.append(Vector3(cos(a) * rr, y, sin(a) * rr))
			dirs.append((Vector3(cos(a), 0.9, sin(a)) + Vector3(rng.randf_range(-0.3, 0.3), 0, rng.randf_range(-0.3, 0.3))).normalized())
		return Kit.bristles(roots, dirs, length, length * 0.07)), fur_mat(), pos)


## Warty cysts stuck to a lathe surface.
static func warts(b: Node3D, prof: PackedVector2Array, n: int, seed: int, mat: Material, size: float, pos := Vector3.ZERO) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var top: float = prof[prof.size() - 1].y
	for i in n:
		var a := rng.randf() * TAU
		var y := rng.randf_range(0.1, top * 0.75)
		var rr := B.lathe_radius(prof, y)
		var s := size * rng.randf_range(0.6, 1.2)
		B.part(b, B.mesh("ps_wart", func(): return Kit.ellipsoid(Vector3.ONE, Callable(), 0.6, 8, 10)), mat,
				pos + Vector3(cos(a) * rr, y, sin(a) * rr), Basis.IDENTITY.scaled(Vector3(s, s * 0.8, s)))


## A breathing hole: dark pit inside a puckered chitin ring, facing outward.
static func spiracle(b: Node3D, at: Vector3, yaw: float, r: float, ctx: Dictionary) -> void:
	var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, PI * 0.5)
	B.part(b, B.mesh("ps_spir_ring", func(): return B._ring_xz(1.0, 0.28)), ctx.trim, at, basis.scaled(Vector3.ONE * r))
	B.part(b, B.mesh("ps_spir_hole", func(): return Kit.ellipsoid(Vector3(0.85, 0.2, 0.85))), B.hole(), at,
			basis.scaled(Vector3.ONE * r))


## A pulsing sac on its own pivot (the pivot is what breathes).
static func sac(r: Node3D, parent: Node3D, at: Vector3, radii: Vector3, mat: Material, phase := 0.0) -> Node3D:
	var piv := Node3D.new()
	piv.position = at
	parent.add_child(piv)
	B.part(piv, B.mesh("ps_sac_%s" % radii, func(): return Kit.ellipsoid(radii, Callable(), 0.7, 14, 16)), mat, Vector3.ZERO)
	r.add_motion(piv, "pulse", 0.05, 0.9, phase)
	return piv


# --- shapes ---

## Base: a huge furry hump of host skin, veins, a ring of spiracles, a
## blood cyst throbbing on top and a puckered orifice gate facing -Z.
static func ps_host_mound(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	var prof := PackedVector2Array([Vector2(2.0, 0), Vector2(1.9, 0.6), Vector2(1.55, 1.4), Vector2(1.0, 2.0),
		Vector2(0.4, 2.3), Vector2(0, 2.35)])
	skin(b, "mound", prof, ctx, 0.3)
	fur(b, "mound", prof, 260, ctx.seed, 0.32, 0.4, 2.2)
	veins(b, "mound", prof, 7, ctx.seed)
	for i in 6:
		var a := float(i) / 6.0 * TAU + 0.3
		spiracle(b, Vector3(cos(a) * 1.72, 0.9, sin(a) * 1.72), -a + PI * 0.5, 0.16, ctx)
	sac(r, b, Vector3(0, 2.4, 0), Vector3(0.55, 0.45, 0.55), blood_sac())
	B.entrance(b, Vector3(0, 0, -1.85), 0.0, 0.9, 0.75, ctx.team)
	B.part(b, B.mesh("ps_mound_band", func(): return B._ring_xz(1.35, 0.07)), ctx.accent, Vector3(0, 1.55, 0))
	B.light(b, ctx.glow, 0.8, 5.0, Vector3(0, 2.6, -0.6))


## House: glossy pale nits glued along three bent hair shafts.
static func ps_egg_clutch(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	skin(b, "clutch_pad", PackedVector2Array([Vector2(1.5, 0), Vector2(1.3, 0.15), Vector2(0, 0.25)]), ctx, 0.2)
	var nit := B.sac(Color(1.0, 0.95, 0.85), Color(0.86, 0.82, 0.76), 0.15)
	for h in 3:
		var a := float(h) / 3.0 * TAU + 0.4
		var base := Vector3(cos(a) * 0.7, 0.1, sin(a) * 0.7)
		var tip := base + Vector3(cos(a) * 0.5, 2.6 + h * 0.3, sin(a) * 0.5)
		B.part(b, B.mesh("ps_hair_%d" % h, func(): return Kit.tube(PackedVector3Array([base, (base + tip) * 0.5 + Vector3(0, 0, 0.2), tip]),
				PackedFloat32Array([0.09, 0.07, 0.04]), 6)), ctx.trim, Vector3.ZERO)
		for k in 4:
			var t := 0.25 + k * 0.18
			var at := base.lerp(tip, t)
			sac(r, b, at + Vector3(0.12, 0, 0), Vector3(0.17, 0.27, 0.17), nit, h + k * 0.7)
	B.part(b, B.mesh("ps_clutch_band", func(): return B._ring_xz(0.9, 0.05)), ctx.accent, Vector3(0, 0.2, 0))


## Feeder: a skin basin brimming with glossy blood, a ribbed rim, bubbles.
static func ps_blood_pool(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	var prof := PackedVector2Array([Vector2(1.9, 0), Vector2(1.95, 0.45), Vector2(1.7, 0.65), Vector2(1.45, 0.4),
		Vector2(0, 0.3)])
	skin(b, "basin", prof, ctx, 0.2)
	var blood := Mat.matte(Color(0.35, 0.02, 0.03), {"roughness": 0.05, "clearcoat": 1.0, "translucency": 0.5,
		"emission_color": BLOOD, "fresnel_glow": 0.4, "mottling": 0.4, "mottle_scale": 4.0})
	B.part(b, B.mesh("ps_blood_surf", func(): return Kit.ellipsoid(Vector3(1.5, 0.08, 1.5))), blood, Vector3(0, 0.48, 0))
	for i in 12:
		var a := float(i) / 12.0 * TAU
		B.horn(b, Vector3(cos(a), 0, sin(a)) * 1.85, -a, 0.75, 0.1, ctx.trim, 1.0)
	for k in 6:
		var a := k * 1.9
		sac(r, b, Vector3(cos(a) * 0.3 * k * 0.3, 0.55, sin(a) * 0.3 * k * 0.3), Vector3(0.12, 0.08, 0.12), blood_sac(), k)
	B.light(b, BLOOD, 0.6, 4.0, Vector3(0, 1.0, 0))


## Tick nursery: an engorged grey-pink tick-shaped sac on eight stubby
## tissue struts, an egg mass glowing under it.
static func ps_tick_nursery(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	var core := sac(r, b, Vector3(0, 1.3, 0.15), Vector3(1.35, 1.0, 1.5), ctx.main)
	B.part(core, B.mesh("ps_nurs_scutum", func(): return Kit.ellipsoid(Vector3(0.7, 0.35, 0.6))), ctx.trim, Vector3(0, 0.55, -1.0))
	for i in 4:
		for sx in [-1.0, 1.0]:
			var z := -0.8 + i * 0.5
			B.horn(b, Vector3(sx * 1.4, 0, z), PI * 0.5 * sx, 1.0, 0.13, ctx.trim, -sx)
	B.part(b, B.mesh("ps_nurs_eggs", func(): return Kit.ellipsoid(Vector3(0.9, 0.3, 0.9), Callable(), 0.6, 12, 12)),
			B.sac(Color(1.0, 0.55, 0.45), Color(0.6, 0.3, 0.25), 0.4), Vector3(0, 0.15, 0.2))
	B.part(core, B.mesh("ps_nurs_band", func(): return B._ring_xz(1.2, 0.06)), ctx.accent, Vector3(0, 0.1, 0))
	B.entrance(b, Vector3(0, 0, -1.7), 0.0, 0.6, 0.55, ctx.team)


## Louse warren: a flat oval mat of thick hair, burrow holes between them.
static func ps_louse_warren(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	var prof := PackedVector2Array([Vector2(1.9, 0), Vector2(1.7, 0.35), Vector2(1.0, 0.55), Vector2(0, 0.6)])
	var mat := skin(b, "warren", prof, ctx, 0.15)
	mat.scale = Vector3(1.0, 1.0, 0.8)
	fur(b, "warren", prof, 420, ctx.seed + 3, 0.9, 0.05, 0.55)
	for i in 5:
		var a := float(i) / 5.0 * TAU + 0.6
		B.part(b, B.mesh("ps_warren_hole", func(): return Kit.ellipsoid(Vector3(0.22, 0.06, 0.18))), B.hole(),
				Vector3(cos(a) * 0.9, 0.55, sin(a) * 0.75))
	B.part(b, B.mesh("ps_warren_band", func(): return B._ring_xz(1.75, 0.06)), ctx.accent, Vector3(0, 0.2, 0))
	sac(r, b, Vector3(0, 0.7, 0), Vector3(0.3, 0.2, 0.3), blood_sac())


## Flea pit: a chitin crater with curled spring arches (jump levers).
static func ps_flea_pit(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	B.mound(b, "ps_crater_%s" % ctx.seed, PackedVector2Array([Vector2(1.9, 0), Vector2(1.7, 0.6), Vector2(1.2, 0.5),
		Vector2(0.8, 0.1), Vector2(0, 0.05)]), ctx.trim, 0.2, ctx.seed)
	for i in 4:
		var a := float(i) / 4.0 * TAU + 0.8
		var at := Vector3(cos(a), 0, sin(a)) * 1.3
		B.part(b, B.mesh("ps_spring_%d" % i, func():
			var pts := PackedVector3Array()
			var rs := PackedFloat32Array()
			for k in 9:
				var t := k / 8.0
				pts.append(Vector3(-cos(a) * t * 1.2, sin(t * PI) * 1.9 + t * 0.4, -sin(a) * t * 1.2))
				rs.append(lerpf(0.16, 0.06, t))
			return Kit.tube(pts, rs, 7)), ctx.main, at)
	B.part(b, B.mesh("ps_pit_hole", func(): return Kit.ellipsoid(Vector3(0.75, 0.05, 0.75))), B.hole(), Vector3(0, 0.06, 0))
	B.part(b, B.mesh("ps_pit_band", func(): return B._ring_xz(1.6, 0.06)), ctx.accent, Vector3(0, 0.45, 0))
	sac(r, b, Vector3(0, 0.3, 0), Vector3(0.25, 0.25, 0.25), B.glow(ctx.glow, 1.0))


## Leech bog: a sunken mud pool with ringed leech-tube arches rising out.
static func ps_leech_bog(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	var mud := Mat.matte(Color(0.2, 0.17, 0.08), {"roughness": 0.25, "clearcoat": 0.8, "mottling": 0.5, "mottle_scale": 5.0})
	B.part(b, B.mesh("ps_bog", func(): return Kit.lathe(PackedVector2Array([Vector2(1.95, 0), Vector2(1.8, 0.25),
			Vector2(1.3, 0.12), Vector2(0, 0.1)]), 22, 0.35, 13)), mud, Vector3.ZERO)
	for i in 3:
		var a := float(i) / 3.0 * TAU
		B.part(b, B.mesh("ps_leech_arch_%d" % i, func():
			var pts := PackedVector3Array()
			var rs := PackedFloat32Array()
			for k in 11:
				var t := k / 10.0
				pts.append(Vector3(cos(a) * lerpf(-0.9, 0.9, t), sin(t * PI) * 1.4, sin(a) * lerpf(-0.9, 0.9, t)))
				rs.append(0.16 * (0.85 + 0.15 * cos(k * PI)))
			return Kit.tube(pts, rs, 8)), ctx.main, Vector3.ZERO)
	for k in 5:
		sac(r, b, Vector3(cos(k * 1.3) * 1.2, 0.2, sin(k * 1.3) * 1.2), Vector3(0.14, 0.1, 0.14), bile_sac(), k)
	B.part(b, B.mesh("ps_bog_band", func(): return B._ring_xz(1.85, 0.05)), ctx.accent, Vector3(0, 0.25, 0))


## Bile cyst (siege): a bulbous yellow-green bladder on a ribbed stalk,
## a puckered nozzle aimed forward.
static func ps_bile_cyst(r: Node3D, ctx: Dictionary) -> void:
	var b: Node3D = r.body
	var stalk := PackedVector2Array([Vector2(1.2, 0), Vector2(0.7, 0.4), Vector2(0.45, 1.2), Vector2(0.5, 1.5)])
	skin(b, "bile_stalk", stalk, ctx, 0.15)
	veins(b, "bile_stalk", stalk, 5, ctx.seed)
	var bl := sac(r, b, Vector3(0, 2.2, 0), Vector3(1.0, 0.85, 1.0), bile_sac())
	B.part(bl, B.mesh("ps_nozzle", func(): return Kit.tube(PackedVector3Array([Vector3.ZERO, Vector3(0, 0.2, -0.5),
			Vector3(0, 0.35, -0.9)]), PackedFloat32Array([0.35, 0.25, 0.2]), 8, 0.8, false, true)), ctx.trim, Vector3(0, 0.2, -0.6))
	spiracle(bl, Vector3(0, 0.55, -1.5), PI, 0.2, ctx)
	B.part(b, B.mesh("ps_bile_band", func(): return B._ring_xz(0.55, 0.06)), ctx.accent, Vector3(0, 1.3, 0))
	B.light(b, BILE, 0.7, 4.0, Vector3(0, 2.2, -1.0))
