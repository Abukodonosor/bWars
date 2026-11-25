## Shared parts and materials for the building models (one script per
## building lives next to this file). Conventions: origin on the ground at
## the footprint centre, entrance facing -Z, size 1.0 fills the default 2.0
## footprint radius. Parts go under the Prop's `body`; the faction scaffold
## under `scaffold` (see prop_anim.gd for construction stages).
##
## Material language per faction, so a glance tells whose base it is:
##   ants     packed soil, twigs and pine-needle thatch, salvaged chitin
##   spiders  grey stone, silk sheets, guy lines and cocoons
##   bees     wax hexagons and honey
## Team colour goes on accents (arches, banners, gems, plates), and each
## mutation building glows in the colour of what it mutates into.
extends RefCounted

const Kit := preload("res://scripts/models/mesh_kit.gd")
const Mat := preload("res://scripts/models/chitin_materials.gd")
const Prop := preload("res://scripts/models/prop_anim.gd")

const DIRT := Color(0.36, 0.25, 0.17)
const DIRT_DARK := Color(0.27, 0.18, 0.12)
const WOOD := Color(0.36, 0.25, 0.15)
const HOLE := Color(0.03, 0.02, 0.02)
const STONE := Color(0.36, 0.34, 0.37)
const SILK := Color(0.82, 0.8, 0.86)
const CHITIN := Color(0.22, 0.13, 0.08)
const SPIDER_CHITIN := Color(0.14, 0.1, 0.12)
const WAX := Color(0.86, 0.62, 0.2)

## Glow colours of what each mutation building produces.
const GLOW := {
	"forge": Color(1.0, 0.6, 0.15), "acid": Color(0.55, 0.95, 0.2), "fire": Color(1.0, 0.35, 0.08),
	"caste": Color(0.95, 0.2, 0.3), "beetle": Color(0.2, 0.9, 0.75), "runner": Color(1.0, 0.85, 0.2),
	"ambush": Color(1.0, 0.7, 0.2), "silk": Color(0.7, 0.85, 1.0), "widow": Color(0.72, 0.3, 1.0),
	"brood": Color(1.0, 0.22, 0.15), "royal": Color(1.0, 0.8, 0.3), "shrine": Color(0.75, 0.4, 1.0),
	"honey": Color(1.0, 0.7, 0.15),
}

## Faction glows (docs/BUILDINGS.md).
const AMBER := Color("ffb347")
const EMBER := Color("ff5a1f")
const SULPHUR := Color("ffd84a")
const VIOLET := Color("9b7bff")
const SILK_TEAL := Color("4fe3d0")
const VENOM := Color("7dff6a")
const BONE := Color(0.86, 0.83, 0.74)
const BASALT := Color(0.12, 0.11, 0.13)

## Species of the building being built (set by the registry around build()):
## red ants build in scorched clay with ember light, yellow ants in sandy
## ochre with sulphur light.
static var species := ""

static var _meshes: Dictionary = {}
static var _silk_sheet_mat: ShaderMaterial


# --- roots ---

## New building root (Prop) with Body and Scaffold children.
static func root(node_name: String, size: float, faction: String) -> Prop:
	var r := Prop.new()
	r.name = node_name
	r.scale = Vector3.ONE * size
	r.faction = faction
	r.body = Node3D.new()
	r.body.name = "Body"
	r.add_child(r.body)
	r.scaffold = Node3D.new()
	r.scaffold.name = "Scaffold"
	r.scaffold.visible = false
	r.add_child(r.scaffold)
	_build_scaffold(r, faction)
	return r


static func use_species(sp: String) -> void:
	species = sp


# --- materials ---

## Packed earth in the species' colour: scorched sooty clay with ember
## glints for red ants, sandy ochre for yellow ants.
static func soil(dark := false) -> ShaderMaterial:
	var c: Color = DIRT_DARK if dark else DIRT
	var extra := {"mottle_scale": 3.0, "mottling": 0.35, "pitting": 0.3, "pit_scale": 30.0}
	match species:
		"red_ants":
			c = Color(0.3, 0.13, 0.08) if not dark else Color(0.18, 0.08, 0.05)
			extra.merge({"mottling": 0.55, "emission_color": EMBER, "fresnel_glow": 0.12}, true)
		"yellow_ants":
			c = Color(0.62, 0.48, 0.25) if not dark else Color(0.5, 0.37, 0.18)
	return Mat.matte(c, extra)


## The building's main light colour: amber (ants), ember (red), sulphur
## (yellow), violet (spiders).
static func main_glow() -> Color:
	match species:
		"red_ants": return EMBER
		"yellow_ants": return SULPHUR
		"spiders": return VIOLET
	return AMBER


## Amber resin: glossy, translucent, faintly lit.
static func resin(energy := 0.25) -> ShaderMaterial:
	var c := main_glow()
	return Mat.glow(c, energy, {"base_color": c.darkened(0.35), "translucency": 0.9, "roughness": 0.15,
		"clearcoat": 1.0, "fresnel_glow": 0.6})


static func bone() -> ShaderMaterial:
	return Mat.matte(BONE, {"roughness": 0.6, "rim": 0.3, "mottling": 0.2, "mottle_scale": 9.0, "pitting": 0.2,
		"pit_scale": 30.0, "translucency": 0.3})


static func basalt() -> ShaderMaterial:
	return Mat.chitin(BASALT, Color.WHITE, 0.0, {"roughness": 0.3, "clearcoat": 0.6, "pitting": 0.35, "pit_scale": 18.0,
		"rim": 0.25, "mottling": 0.2})


## Team-coloured silk (spider banners, thread accents).
static func team_silk(team: Color) -> ShaderMaterial:
	return Mat.matte(Color(0.8, 0.8, 0.85), {"team_mix": 0.85, "team_color": team, "translucency": 0.6, "rim": 0.45,
		"roughness": 0.7, "fuzz": 0.3})


static func wood() -> ShaderMaterial:
	return Mat.matte(WOOD, {"roughness": 0.8, "band_freq": 14.0, "band_axis": Vector3(0, 1, 0), "band_strength": 0.2,
		"mottling": 0.3, "mottle_scale": 20.0, "rim": 0.3})


static func needles() -> ShaderMaterial:
	return Mat.matte(Color(0.42, 0.28, 0.14), {"roughness": 0.75, "mottling": 0.4, "mottle_scale": 25.0,
		"rim": 0.3, "rim_tint": 0.7, "translucency": 0.3})


static func hole() -> ShaderMaterial:
	return Mat.matte(HOLE, {"rim": 0.0, "paint_gradient": 0.0})


static func stone() -> ShaderMaterial:
	return Mat.matte(STONE, {"mottle_scale": 2.5, "mottling": 0.35, "rim": 0.3, "pitting": 0.3, "pit_scale": 26.0})


static func silk() -> ShaderMaterial:
	return Mat.matte(SILK.darkened(0.18), {"rim": 0.25, "rim_tint": 0.3, "mottling": 0.15, "paint_gradient": 0.35,
		"roughness": 0.75, "translucency": 0.3, "fuzz": 0.2, "fuzz_color": Color(0.9, 0.9, 0.95)})


static func silk_sheet() -> ShaderMaterial:
	if _silk_sheet_mat == null:
		_silk_sheet_mat = ShaderMaterial.new()
		_silk_sheet_mat.shader = preload("res://assets/shaders/silk.gdshader")
	return _silk_sheet_mat


static func chitin(team: Color, spider := false) -> ShaderMaterial:
	return Mat.chitin(SPIDER_CHITIN if spider else CHITIN, team, 0.0, {"roughness": 0.4, "clearcoat": 0.8,
		"clearcoat_roughness": 0.15, "pitting": 0.3, "pit_scale": 25.0, "rim": 0.25})


## Team-coloured lacquered chitin for accents.
static func team_plate(team: Color) -> ShaderMaterial:
	return Mat.chitin(Color(0.3, 0.2, 0.1), team, 0.9, {"rim": 0.35, "roughness": 0.35, "clearcoat": 0.8,
		"pitting": 0.2, "pit_scale": 30.0})


static func wax() -> ShaderMaterial:
	return Mat.chitin(WAX.darkened(0.15), Color.WHITE, 0.0, {"roughness": 0.4, "clearcoat": 0.5, "clearcoat_roughness": 0.2,
		"translucency": 0.25, "mottling": 0.15, "mottle_scale": 8.0, "rim": 0.15, "rim_tint": 0.8})


static func glow(color: Color, energy := 1.6) -> ShaderMaterial:
	return Mat.glow(color, energy, {"translucency": 0.6})


## Translucent glowing sac (venom bladders, brood pods, eggs).
static func sac(color: Color, base: Color, energy := 0.5) -> ShaderMaterial:
	return Mat.glow(color, energy, {"base_color": base, "fresnel_glow": 1.4, "roughness": 0.25, "clearcoat": 1.0,
		"translucency": 0.9, "mottling": 0.2, "mottle_scale": 6.0})


# --- parts ---

static func part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, basis := Basis.IDENTITY) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.transform = Transform3D(basis, pos)
	parent.add_child(mi, true)
	return mi


static func mesh(key: String, make: Callable) -> Mesh:
	if not _meshes.has(key):
		_meshes[key] = make.call()
	return _meshes[key]


## Lumpy mound from a (radius, height) profile.
static func mound(parent: Node3D, key: String, profile: PackedVector2Array, mat: Material, noise := 0.16,
		seed := 7, pos := Vector3.ZERO, segs := 28) -> MeshInstance3D:
	return part(parent, mesh("mound_" + key, func(): return Kit.lathe(profile, segs, noise, seed)), mat, pos)


## Pine needles and twigs lying on a lathe surface (one merged mesh).
static func thatch(parent: Node3D, key: String, profile: PackedVector2Array, count: int, seed: int,
		max_y := -1.0) -> MeshInstance3D:
	return part(parent, mesh("thatch_" + key, func(): return _thatch(profile, count, seed, max_y)), needles(), Vector3.ZERO)


## Dark doorway with a soil lip and an optional team arch, facing `yaw`.
static func entrance(parent: Node3D, at: Vector3, yaw: float, w: float, h: float, team: Variant = null,
		lip_mat: Material = null) -> void:
	var b := Basis(Vector3.UP, yaw)
	part(parent, mesh("door_%s_%s" % [w, h], func(): return _half_disc(w, h)), hole(), at + b * Vector3(0, 0, -0.02), b)
	if lip_mat != null:
		part(parent, mesh("lip_%s_%s" % [w, h], func(): return _arch(w * 1.12, h * 1.08, 0.12)), lip_mat,
				at + b * Vector3(0, 0.1, 0.04), b)
	if team != null:
		part(parent, mesh("arch_%s_%s" % [w, h], func(): return _arch(w, h * 1.03, 0.08)), team_plate(team),
				at + Vector3(0, 0.07, 0), b)


## Curved tusk rising from the ground (salvaged chitin, fangs).
static func horn(parent: Node3D, at: Vector3, yaw: float, h: float, r: float, mat: Material, sx := 1.0) -> MeshInstance3D:
	return part(parent, mesh("horn_%s_%s_%s" % [h, r, sx], func(): return _horn(sx, h, r)), mat, at, Basis(Vector3.UP, yaw))


## Team leaf (ants) or silk pennant (spiders) on a twig pole, swaying.
static func banner(prop: Prop, parent: Node3D, at: Vector3, team: Color, height := 1.3) -> void:
	var pole := part(parent, mesh("pole_%s" % height, func(): return Kit.tube(PackedVector3Array(
			[Vector3.ZERO, Vector3(0.05, height * 0.46, 0), Vector3(0.0, height, 0.05)]),
			PackedFloat32Array([0.06, 0.045, 0.03]), 8)), wood(), at)
	var flag := Node3D.new()
	flag.position = Vector3(0, height * 0.96, 0.05)
	pole.add_child(flag)
	var leaf := part(flag, mesh("banner_leaf", func(): return _leaf(0.55, 0.28)), team_plate(team),
			Vector3(0.0, -0.3, -0.02), Basis(Vector3.BACK, PI * 0.5) * Basis(Vector3.RIGHT, PI * 0.5))
	leaf.name = "Banner"
	prop.add_motion(flag, "sway", 0.18, 1.4)


## Glowing orb/gem that pulses.
static func gem(prop: Prop, parent: Node3D, at: Vector3, r: float, mat: Material, phase := 0.0,
		look := Vector3.ZERO) -> MeshInstance3D:
	var g := part(parent, mesh("gem_%s" % r, func(): return Kit.ellipsoid(Vector3(r, r * 1.2, r * 0.8), Callable(), 1.0, 8, 10)),
			mat, at)
	if look != Vector3.ZERO:
		g.basis = Basis.looking_at(look)
	prop.add_motion(g, "pulse", 0.07, 2.0, phase)
	return g


## Silk cocoon, optionally hanging from a thread to `hang_from`.
static func cocoon(parent: Node3D, at: Vector3, r: float, length: float, mat: Material, hang_from: Variant = null) -> MeshInstance3D:
	var c := part(parent, mesh("cocoon_%s_%s" % [r, length], func(): return Kit.ellipsoid(Vector3(r, length, r),
			func(t: float) -> float: return 0.85 + 0.15 * sin(t * PI * 4.0), 0.7, 12, 12)), mat, at)
	if hang_from != null:
		strand(parent, hang_from, at + Vector3(0, length, 0), 0.0)
	return c


## Silk line between two points sagging by `sag`.
static func strand(parent: Node3D, a: Vector3, b: Vector3, sag := 0.2, r := 0.016) -> MeshInstance3D:
	var mid := a.lerp(b, 0.5) + Vector3(0, -sag, 0)
	var path := Kit.smooth_path(PackedVector3Array([a, mid, b]), PackedFloat32Array([r, r * 0.8, r]), 5)
	var key := "strand_%s_%s_%s_%s" % [a, b, sag, r]
	return part(parent, mesh(key, func(): return Kit.tube(path[0], path[1], 4, 0.95, false, false)), silk(), Vector3.ZERO)


## Vertical orb web (radial spokes + spiral) in the XY plane, centred at 0.
static func orb_web(parent: Node3D, at: Vector3, radius: float, yaw := 0.0) -> MeshInstance3D:
	var m := part(parent, mesh("orb_%s" % radius, func(): return _orb_web(radius, 16, 9)), silk(), at, Basis(Vector3.UP, yaw))
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m


## Ring of twig stakes (palisade).
static func palisade(parent: Node3D, radius: float, count: int, height: float, gap_at := -1.0, seed := 3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for i in count:
		var a := float(i) / count * TAU
		if gap_at >= 0.0 and absf(wrapf(a - gap_at, -PI, PI)) < 0.45:
			continue
		var h := height * rng.randf_range(0.8, 1.15)
		part(parent, mesh("stake_%d" % (i % 4), func(): return _stake(height * (0.85 + (i % 4) * 0.1))), wood(),
				Vector3(cos(a) * radius, 0, sin(a) * radius),
				Basis(Vector3.UP, -a) * Basis(Vector3.BACK, rng.randf_range(-0.12, 0.12)) * Basis.from_scale(Vector3(1, h / height, 1)))


## Wax honeycomb block: a cluster of hexagonal cells, open on top.
static func comb(parent: Node3D, at: Vector3, rings: int, cell: float, height: float, mat: Material,
		honey: Material = null) -> void:
	part(parent, mesh("comb_%s_%s_%s" % [rings, cell, height], func(): return _comb(rings, cell, height)), mat, at)
	if honey != null:
		part(parent, mesh("comb_honey_%s_%s" % [rings, cell], func(): return _comb_fill(rings, cell)), honey,
				at + Vector3(0, height * 0.82, 0))


## Twisted, tapering spire (towers): a loft up +Y with a slow twist and lumps.
static func spire(parent: Node3D, key: String, height: float, base_r: float, mat: Material, twist := 1.5,
		seed := 5) -> MeshInstance3D:
	return part(parent, mesh("spire_" + key, func(): return _spire(height, base_r, twist, seed)), mat, Vector3.ZERO)


static func pebbles(parent: Node3D, ring: float, count: int, seed: int, mat: Material) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for i in count:
		var a := rng.randf() * TAU
		var d := ring + rng.randf_range(-0.15, 0.35)
		var r := rng.randf_range(0.07, 0.18)
		part(parent, mesh("pebble", func(): return Kit.ellipsoid(Vector3(1, 0.6, 0.85), Callable(), 0.6, 6, 8)), mat,
				Vector3(cos(a) * d, r * 0.3, sin(a) * d), Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * r))


## Small coloured light; omitted when the preset says so (low, for iGPUs).
static func light(parent: Node3D, color: Color, energy: float, range_: float, at: Vector3) -> void:
	var rs: GDScript = load("res://scripts/render_settings.gd")
	if not bool((rs.get("current") as Dictionary).get("building_lights", true)):
		return
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = range_
	l.position = at
	l.shadow_enabled = false
	parent.add_child(l)


# --- scaffolds (construction stage) ---

static func _build_scaffold(r: Prop, faction: String) -> void:
	var s := r.scaffold
	match faction:
		"spiders":
			# Silk guy-lines up to a peak and a wrapped base ring.
			var peak := Vector3(0, 2.0, 0)
			for i in 8:
				var a := float(i) / 8 * TAU
				strand(s, Vector3(cos(a) * 1.9, 0.02, sin(a) * 1.9), peak, 0.0, 0.02)
			part(s, mesh("scaf_silk_ring", func(): return _ring_xz(1.3, 0.08)), silk(), Vector3(0, 0.6, 0))
			part(s, mesh("scaf_heap_silk", func(): return Kit.lathe(PackedVector2Array([Vector2(1.5, 0), Vector2(1.2, 0.2),
					Vector2(0.5, 0.35), Vector2(0, 0.38)]), 18, 0.25, 4)), stone(), Vector3.ZERO)
		"bees":
			for i in 6:
				var a := float(i) / 6 * TAU
				part(s, mesh("scaf_wax_strut", func(): return Kit.limb(2.2, 0.06, 0.04, 1.0, 6)), wax(),
						Vector3(cos(a) * 1.4, 0, sin(a) * 1.4), Basis(Vector3.BACK, PI * 0.5))
			part(s, mesh("scaf_wax_ring", func(): return _ring_xz(1.4, 0.06)), wax(), Vector3(0, 1.2, 0))
		_:
			# Twig poles leaning into a cone, lashed with two rings; a heap of soil.
			for i in 7:
				var a := float(i) / 7 * TAU
				var foot := Vector3(cos(a) * 1.8, 0, sin(a) * 1.8)
				var top := Vector3(cos(a) * 0.25, 2.3, sin(a) * 0.25)
				part(s, mesh("scaf_pole_%d" % i, func(): return Kit.tube(PackedVector3Array([foot, foot.lerp(top, 0.5), top]),
						PackedFloat32Array([0.05, 0.04, 0.03]), 6)), wood(), Vector3.ZERO)
			for y in [0.7, 1.5]:
				var rr := lerpf(1.8, 0.25, y / 2.3)
				part(s, mesh("scaf_ring_%s" % y, func(): return _ring_xz(rr, 0.035)), wood(), Vector3(0, y, 0))
			part(s, mesh("scaf_heap_soil", func(): return Kit.lathe(PackedVector2Array([Vector2(1.5, 0), Vector2(1.2, 0.25),
					Vector2(0.5, 0.42), Vector2(0, 0.45)]), 18, 0.3, 9)), soil(true), Vector3.ZERO)


# --- mesh recipes ---

static func _horn(sx: float, h: float, r: float) -> ArrayMesh:
	var path := Kit.smooth_path(PackedVector3Array([Vector3.ZERO, Vector3(sx * 0.05, h * 0.45, -0.12),
			Vector3(sx * 0.02, h * 0.85, -0.05), Vector3(-sx * 0.1, h, 0.15)]),
			PackedFloat32Array([r, r * 0.8, r * 0.45, 0.01]), 4)
	# No start cap: horns grow out of the ground, a dome would poke below it.
	return Kit.tube(path[0], path[1], 9, 0.7, false, true)


static func _ring_xz(radius: float, r: float) -> ArrayMesh:
	var pts := PackedVector3Array()
	var rs := PackedFloat32Array()
	for i in 33:
		var a := -float(i) / 32 * TAU
		pts.append(Vector3(cos(a) * radius, 0, sin(a) * radius))
		rs.append(r)
	return Kit.tube(pts, rs, 6, 0.7, false, false)


## Chitin rib hugging a lathe profile on the +X side, ending in a hook.
static func rib(profile: PackedVector2Array, top: float) -> ArrayMesh:
	var ctrl := PackedVector3Array()
	var rs := PackedFloat32Array()
	for k in 5:
		var y := 0.17 + (top - 0.17) * k / 4.0
		ctrl.append(Vector3(lathe_radius(profile, y) + 0.08, y, 0))
		rs.append(lerpf(0.17, 0.08, k / 4.0))
	ctrl.append(ctrl[4] + Vector3(0.25, 0.35, 0))
	rs.append(0.015)
	var path := Kit.smooth_path(ctrl, rs, 4)
	return Kit.tube(path[0], path[1], 8)


static func _half_disc(w: float, h: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 16
	for i in n:
		var a0 := float(i) / n * PI
		var a1 := float(i + 1) / n * PI
		for v: Vector3 in [Vector3.ZERO, Vector3(cos(a0) * w, sin(a0) * h, 0), Vector3(cos(a1) * w, sin(a1) * h, 0)]:
			st.set_normal(Vector3.FORWARD)
			st.set_color(Color(1, 1, 1))
			st.add_vertex(v)
	return st.commit()


static func _arch(w: float, h: float, r: float) -> ArrayMesh:
	var pts := PackedVector3Array()
	var rs := PackedFloat32Array()
	for i in 13:
		var a := float(i) / 12 * PI
		pts.append(Vector3(cos(a) * w, sin(a) * h, 0))
		rs.append(r * (1.0 + 0.3 * sin(a)))
	return Kit.tube(pts, rs, 8)


static func _leaf(length: float, width: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.create_from(Kit.ellipsoid(Vector3(width, 0.035, length),
			func(t: float) -> float: return pow(sin(t * PI), 0.4) * (0.75 + 0.25 * t), 0.75, 12, 12), 0)
	st.append_from(Kit.tube(PackedVector3Array([Vector3(0, 0.03, length * 0.95),
			Vector3(0, 0.04, -length * 0.85)]), PackedFloat32Array([0.025, 0.008]), 5, 0.85), 0,
			Transform3D.IDENTITY)
	return st.commit()


static func leaf(length: float, width: float) -> ArrayMesh:
	return _leaf(length, width) as ArrayMesh


static func _stake(h: float) -> ArrayMesh:
	return Kit.tube(PackedVector3Array([Vector3.ZERO, Vector3(0.02, h * 0.5, 0), Vector3(0, h, 0.01)]),
			PackedFloat32Array([0.07, 0.06, 0.012]), 7)


static func _thatch(profile: PackedVector2Array, count: int, seed: int, max_y: float) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := profile[profile.size() - 1].y if max_y < 0.0 else max_y
	for i in count:
		var y := pow(rng.randf(), 0.8) * top * 0.95
		var a := rng.randf() * TAU
		var r := lathe_radius(profile, y)
		var n := Vector3(cos(a), 0.0, sin(a))
		var p := n * (r + 0.015) + Vector3(0, y, 0)
		var tangent := Vector3(-n.z, 0, n.x).rotated(n, rng.randf_range(-PI, PI))
		var l := rng.randf_range(0.12, 0.28) if i % 9 != 0 else rng.randf_range(0.3, 0.5)
		var w := 0.008 if i % 9 != 0 else 0.018
		var tube := Kit.tube(PackedVector3Array([p - tangent * l * 0.5, p + tangent * l * 0.5 + n * 0.01]),
				PackedFloat32Array([w, w * 0.7]), 4, 0.8, false, false)
		st.append_from(tube, 0, Transform3D.IDENTITY)
	return st.commit()


## Radial sheet of silk between an inner ring and an outer ring on the ground.
static func web_sheet(r_in: float, y_in: float, r_out: float, y_out: float, spokes: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 6
	var segs := spokes * 3
	var rows: Array[PackedVector3Array] = []
	for i in rings + 1:
		var t := float(i) / rings
		var row := PackedVector3Array()
		for j in segs + 1:
			var a := float(j) / segs * TAU
			var between := absf(sin(float(j) / 3.0 * PI))
			var r := lerpf(r_in, r_out, t)
			var y := lerpf(y_in, y_out, pow(t, 0.7)) - sin(t * PI) * (0.25 + 0.15 * between)
			row.append(Vector3(cos(a) * r, maxf(y, 0.02), sin(a) * r))
		rows.append(row)
	for i in rings:
		for j in segs:
			var q := [rows[i][j], rows[i][j + 1], rows[i + 1][j + 1], rows[i + 1][j]]
			for k in [0, 2, 1, 0, 3, 2]:
				st.set_color(Color(1, 0, 1))
				st.add_vertex(q[k])
	st.generate_normals()
	return st.commit()


static func _orb_web(radius: float, spokes: int, turns: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in spokes:
		var a := float(i) / spokes * TAU
		var t := Kit.tube(PackedVector3Array([Vector3.ZERO, Vector3(cos(a), sin(a), 0) * radius]),
				PackedFloat32Array([0.012, 0.01]), 3, 0.95, false, false)
		st.append_from(t, 0, Transform3D.IDENTITY)
	var pts := PackedVector3Array()
	var rs := PackedFloat32Array()
	var n := turns * spokes
	for i in n + 1:
		var a := float(i) / spokes * TAU
		var r := lerpf(radius * 0.12, radius * 0.95, float(i) / n)
		pts.append(Vector3(cos(a), sin(a), 0) * r)
		rs.append(0.008)
	st.append_from(Kit.tube(pts, rs, 3, 0.95, false, false), 0, Transform3D.IDENTITY)
	return st.commit()


## Hex cells in axial rings, as walls (thin prisms), open on top.
static func _comb(rings: int, cell: float, height: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for c in _hex_centres(rings, cell):
		for k in 6:
			var a0 := float(k) / 6 * TAU + PI / 6
			var a1 := float(k + 1) / 6 * TAU + PI / 6
			var p0 := c + Vector3(cos(a0), 0, sin(a0)) * cell * 0.58
			var p1 := c + Vector3(cos(a1), 0, sin(a1)) * cell * 0.58
			var h := height * (0.92 + 0.08 * sin(c.x * 7.0 + c.z * 5.0))
			# Both sides of the wall segment (the cells are open).
			var out := (p0 + p1) * 0.5 - c
			var top0 := p0 + Vector3(0, h, 0)
			var top1 := p1 + Vector3(0, h, 0)
			for side in [1.0, -1.0]:
				var d: Vector3 = out * side
				_tri(st, p0, p1, top1, d, height)
				_tri(st, p0, top1, top0, d, height)
		# Cell floor.
		for k in 6:
			var a0 := float(k) / 6 * TAU + PI / 6
			var a1 := float(k + 1) / 6 * TAU + PI / 6
			var y := Vector3(0, height * 0.2, 0)
			_tri(st, c + y, c + Vector3(cos(a0), 0, sin(a0)) * cell * 0.58 + y, c + Vector3(cos(a1), 0, sin(a1)) * cell * 0.58 + y,
					Vector3.UP, height)
	return st.commit()


## One flat triangle whose clockwise front face (and normal) points along
## `facing`; vertex order is swapped when needed.
static func _tri(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, facing: Vector3, height: float) -> void:
	var n := (p2 - p0).cross(p1 - p0)
	if n.dot(facing) < 0.0:
		var t := p1
		p1 = p2
		p2 = t
		n = -n
	n = n.normalized()
	for v: Vector3 in [p0, p1, p2]:
		st.set_normal(n)
		st.set_color(Color(lerpf(0.55, 1.0, v.y / maxf(height, 0.01)), 1, 1))
		st.add_vertex(v)


## Honey surface in some of the cells.
static func _comb_fill(rings: int, cell: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var i := 0
	for c in _hex_centres(rings, cell):
		i += 1
		if i % 3 == 0:
			continue
		for k in 6:
			var a0 := float(k) / 6 * TAU + PI / 6
			var a1 := float(k + 1) / 6 * TAU + PI / 6
			_tri(st, c, c + Vector3(cos(a0), 0, sin(a0)) * cell * 0.5, c + Vector3(cos(a1), 0, sin(a1)) * cell * 0.5,
					Vector3.UP, 1.0)
	return st.commit()


static func _hex_centres(rings: int, cell: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for q in range(-rings, rings + 1):
		for r in range(maxi(-rings, -q - rings), mini(rings, -q + rings) + 1):
			out.append(Vector3(cell * (q + r * 0.5), 0, cell * r * 0.866))
	return out


static func _spire(height: float, base_r: float, twist: float, seed: int) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = seed
	noise.frequency = 2.0
	var spine := PackedVector3Array()
	var rx := PackedFloat32Array()
	var ry := PackedFloat32Array()
	var n := 10
	for i in n + 1:
		var t := float(i) / n
		var r := base_r * (1.0 - t * 0.85) * (1.0 + noise.get_noise_1d(t * 5.0) * 0.25)
		# Start above y = 0: the loft's end cap pokes out past the first ring.
		spine.append(Vector3(sin(t * twist * PI) * base_r * 0.18, lerpf(base_r * 0.2, height, t), cos(t * twist * PI) * base_r * 0.18 - base_r * 0.18))
		rx.append(r)
		ry.append(r)
	return Kit.loft(spine, rx, ry, 14, 3, 0.6)


## Radius of a lathe profile at height y (linear between profile points).
static func lathe_radius(profile: PackedVector2Array, y: float) -> float:
	for i in profile.size() - 1:
		var a := profile[i]
		var b := profile[i + 1]
		if y >= a.y and y <= b.y and b.y > a.y:
			return lerpf(a.x, b.x, (y - a.y) / (b.y - a.y))
	return profile[0].x
