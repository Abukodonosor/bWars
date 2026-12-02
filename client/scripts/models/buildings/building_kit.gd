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
extends "res://scripts/models/buildings/building_kit/kit_materials.gd"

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



# --- parts ---

static func part(parent: Node3D, mesh_: Mesh, mat: Material, pos: Vector3, basis := Basis.IDENTITY) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh_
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
		seed_value := 7, pos := Vector3.ZERO, segs := 28) -> MeshInstance3D:
	return part(parent, mesh("mound_" + key, func(): return Kit.lathe(profile, segs, noise, seed_value)), mat, pos)


## Pine needles and twigs lying on a lathe surface (one merged mesh).
static func thatch(parent: Node3D, key: String, profile: PackedVector2Array, count: int, seed_value: int,
		max_y := -1.0) -> MeshInstance3D:
	return part(parent, mesh("thatch_" + key, func(): return _thatch(profile, count, seed_value, max_y)), needles(), Vector3.ZERO)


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
	var leaf_node := part(flag, mesh("banner_leaf", func(): return _leaf(0.55, 0.28)), team_plate(team),
			Vector3(0.0, -0.3, -0.02), Basis(Vector3.BACK, PI * 0.5) * Basis(Vector3.RIGHT, PI * 0.5))
	leaf_node.name = "Banner"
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
static func palisade(parent: Node3D, radius: float, count: int, height: float, gap_at := -1.0, seed_value := 3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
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
		seed_value := 5) -> MeshInstance3D:
	return part(parent, mesh("spire_" + key, func(): return _spire(height, base_r, twist, seed_value)), mat, Vector3.ZERO)


static func pebbles(parent: Node3D, ring: float, count: int, seed_value: int, mat: Material) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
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
