## Builds buildings and resource nodes. Same conventions as the insect models:
## origin on the ground at the footprint centre, front (entrance) facing -Z,
## sized to the sim radius (buildings 2.0, resource nodes 1.0).
extends RefCounted

const Kit := preload("res://scripts/models/mesh_kit.gd")
const Mat := preload("res://scripts/models/chitin_materials.gd")
const Prop := preload("res://scripts/models/prop_anim.gd")

const DIRT := Color(0.36, 0.25, 0.17)
const DIRT_DARK := Color(0.3, 0.2, 0.13)
const HOLE := Color(0.03, 0.02, 0.02)
const STONE := Color(0.36, 0.33, 0.38)
const SILK := Color(0.74, 0.72, 0.8)
const SPIDER_CHITIN := Color(0.2, 0.14, 0.24)

static var _meshes: Dictionary = {}


static func ant_hive(team: Color, size := 1.0) -> Node3D:
	var root := Prop.new()
	root.name = "AntHive"
	root.scale = Vector3.ONE * size
	var dirt := Mat.matte(DIRT, {"mottle_scale": 3.0, "mottling": 0.35})
	var dirt_dark := Mat.matte(DIRT_DARK, {"mottle_scale": 4.0})
	var hole := Mat.matte(HOLE, {"rim": 0.0, "paint_gradient": 0.0})
	var team_m := Mat.chitin(Color(0.3, 0.2, 0.1), team, 0.9, {"rim": 0.6, "roughness": 0.3})
	var chitin := Mat.chitin(Color(0.25, 0.15, 0.09), team, 0.0, {"roughness": 0.3})

	var profile := PackedVector2Array([Vector2(2.05, 0), Vector2(1.98, 0.3), Vector2(1.7, 0.9),
		Vector2(1.25, 1.5), Vector2(0.75, 1.95), Vector2(0.5, 2.15), Vector2(0.42, 2.3),
		Vector2(0.3, 2.28), Vector2(0.0, 2.1)])
	_part(root, _mesh("hive_mound", func(): return Kit.lathe(profile, 28, 0.16, 7)), dirt, Vector3.ZERO)
	# Packed-earth terrace rings: built, not just heaped.
	for y in [0.55, 1.15, 1.7]:
		var rr := _lathe_radius(profile, y)
		var ring := _part(root, _mesh("hive_terrace_%s" % y, func(): return _ring_xz(rr * 0.99, 0.09)),
				dirt_dark, Vector3(0, y, 0))
		ring.scale = Vector3(1, 0.7, 1)
	# Giant chitin ribs arching up the flanks: salvaged carapace as structure.
	for a in [0.75, 2.35, 3.9, 5.5]:
		var rib := _part(root, _mesh("hive_rib", func(): return _rib(profile)), chitin, Vector3.ZERO)
		rib.basis = Basis(Vector3.UP, a)
	# Side mounds break the perfect cone into a colony silhouette.
	var side := PackedVector2Array([Vector2(0.95, 0), Vector2(0.85, 0.35), Vector2(0.55, 0.75),
		Vector2(0.25, 0.95), Vector2(0.0, 1.0)])
	for p in [[Vector3(1.35, 0, 0.7), 1.0], [Vector3(-1.25, 0, 0.95), 0.8], [Vector3(-0.3, 0, 1.5), 0.7]]:
		var m := _part(root, _mesh("hive_side", func(): return Kit.lathe(side, 18, 0.2, 3)), dirt, p[0])
		m.scale = Vector3.ONE * p[1]
	# Chimney hole at the top.
	_part(root, _mesh("hive_top_hole", func(): return Kit.ellipsoid(Vector3(0.3, 0.1, 0.3))), hole,
			Vector3(0, 2.25, 0))

	# Main entrance on the front: dark tunnel framed by chitin tusks and a
	# team-coloured arch, the hive's "face".
	var front := Vector3(0, 0, -2.2)   # proud of the noisy mound surface
	# Doorway: a flat black disc filling the arch reads as a deep tunnel.
	_part(root, _mesh("hive_door", func(): return _half_disc(0.56, 0.62)), hole,
			front + Vector3(0, 0.0, -0.02))
	# Shoulder mounds flank the doorway so it reads as a gate.
	for sx in [-1.0, 1.0]:
		var sh := _part(root, _mesh("hive_side", func(): return Kit.lathe(side, 18, 0.2, 3)), dirt,
				front + Vector3(sx * 0.95, 0, 0.45))
		sh.scale = Vector3.ONE * 0.6
	_part(root, _mesh("hive_arch", func(): return _arch(0.62, 0.66, 0.1)), team_m,
			front + Vector3(0, 0.02, 0.0))
	for sx in [-1.0, 1.0]:
		var tusk := _part(root, _mesh("hive_tusk_%s" % sx, func(): return _horn(sx, 1.25, 0.16)), chitin,
				front + Vector3(sx * 0.85, 0.16, 0.05))
		tusk.basis = Basis(Vector3.UP, sx * 0.25)

	# Amber resin nodules in the team colour, glowing out of the dirt.
	var nodules := [[0.6, 1.2], [2.1, 0.7], [3.3, 1.5], [4.4, 0.5], [5.5, 1.1], [1.4, 1.75]]
	for i in nodules.size():
		var a: float = nodules[i][0]
		var y: float = nodules[i][1]
		var r := _lathe_radius(profile, y) + 0.02
		var g := _part(root, _mesh("hive_gem", func(): return Kit.ellipsoid(Vector3(0.13, 0.16, 0.1),
				Callable(), 1.0, 8, 10)), Mat.team_glow(team, 1.6), Vector3(cos(a) * r, y, sin(a) * r))
		g.basis = Basis.looking_at(Vector3(cos(a), 0.2, sin(a)))
		root.add_motion(g, "pulse", 0.08, 2.0, i * 1.3)

	# Leaf banner on a twig: the team flag.
	var pole := _part(root, _mesh("hive_pole", func(): return Kit.tube(PackedVector3Array(
			[Vector3.ZERO, Vector3(0.05, 0.6, 0), Vector3(0.0, 1.3, 0.05)]),
			PackedFloat32Array([0.06, 0.045, 0.03]), 8)), dirt_dark, Vector3(0.25, 2.1, 0.15))
	var flag := Node3D.new()
	flag.position = Vector3(0, 1.25, 0.05)
	pole.add_child(flag)
	var leaf := _part(flag, _mesh("leaf_banner", func(): return _leaf(0.55, 0.28)), team_m,
			Vector3(0.0, -0.3, -0.02))
	leaf.basis = Basis(Vector3.BACK, PI * 0.5) * Basis(Vector3.RIGHT, PI * 0.5)
	root.add_motion(flag, "sway", 0.18, 1.4)

	_pebbles(root, 2.0, 14, 11, Mat.matte(Color(0.5, 0.45, 0.4)))
	return root


static func spider_nest(team: Color, size := 1.0) -> Node3D:
	var root := Prop.new()
	root.name = "SpiderNest"
	root.scale = Vector3.ONE * size
	var stone := Mat.matte(STONE, {"mottle_scale": 2.5, "mottling": 0.35, "rim": 0.3})
	var silk := Mat.matte(SILK.darkened(0.12), {"rim": 0.3, "rim_tint": 0.3, "mottling": 0.12, "paint_gradient": 0.3,
			"roughness": 0.7})
	var hole := Mat.matte(HOLE, {"rim": 0.0, "paint_gradient": 0.0})
	var chitin := Mat.chitin(SPIDER_CHITIN, team, 0.0, {"roughness": 0.25})
	var team_m := Mat.chitin(SPIDER_CHITIN, team, 0.9, {"rim": 0.6})

	# Rocky outcrop with a silk funnel rising out of it (funnel-web lair).
	var rock := PackedVector2Array([Vector2(2.0, 0), Vector2(1.9, 0.35), Vector2(1.55, 0.8),
		Vector2(1.0, 1.05), Vector2(0.0, 1.1)])
	_part(root, _mesh("nest_rock", func(): return Kit.lathe(rock, 22, 0.28, 5)), stone, Vector3.ZERO)
	var funnel := PackedVector2Array([Vector2(1.15, 0.85), Vector2(1.0, 1.35), Vector2(0.72, 1.95),
		Vector2(0.55, 2.45), Vector2(0.62, 2.7), Vector2(0.75, 2.8), Vector2(0.45, 2.72),
		Vector2(0.3, 2.4)])
	_part(root, _mesh("nest_funnel", func(): return Kit.lathe(funnel, 22, 0.1, 9, 0.75)), silk,
			Vector3(0.1, 0, 0.25))
	_part(root, _mesh("nest_mouth", func(): return Kit.ellipsoid(Vector3(0.42, 0.06, 0.42))), hole,
			Vector3(0.1, 2.62, 0.25))

	# Silk guy-lines from the funnel to stakes on the ground.
	for i in 7:
		var a := float(i) / 7 * TAU + 0.3
		var top := Vector3(0.1 + cos(a) * 0.62, 2.35, 0.25 + sin(a) * 0.62)
		var foot := Vector3(cos(a) * 2.25, 0.02, sin(a) * 2.25)
		var mid := top.lerp(foot, 0.5) + Vector3(0, -0.25, 0)
		var path := Kit.smooth_path(PackedVector3Array([top, mid, foot]),
				PackedFloat32Array([0.025, 0.018, 0.022]), 6)
		_part(root, _mesh("nest_strand_%d" % i, func(): return Kit.tube(path[0], path[1], 5, 0.9)), silk,
				Vector3.ZERO)

	# Curved fang spikes around the base, team-tipped.
	for i in 5:
		var a := float(i) / 5 * TAU + 0.9
		var p := Vector3(cos(a) * 1.55, 0.2, sin(a) * 1.55)
		var spike := _part(root, _mesh("nest_spike", func(): return _horn(1.0, 1.1, 0.15)), chitin, p)
		spike.basis = Basis(Vector3.UP, -a + PI * 0.5)
		var tip := _part(spike, _mesh("nest_spike_tip", func(): return Kit.ellipsoid(
				Vector3(0.09, 0.09, 0.09))), team_m, Vector3(0.0, 0.0, 0.0))
		tip.position = Vector3(0.0, 0.05, 0.0)

	# Egg sacs, glowing faintly in the team colour, breathing.
	# Clutch sits on the rock shelf in front of the funnel, where it is seen.
	var eggs := [[Vector3(-0.85, 0.72, -0.85), 0.34], [Vector3(-0.4, 0.75, -1.05), 0.27],
		[Vector3(-1.15, 0.6, -0.35), 0.26], [Vector3(0.95, 0.7, -0.75), 0.3]]
	for i in eggs.size():
		var r: float = eggs[i][1]
		var e := _part(root, _mesh("egg_%s" % r, func(): return Kit.ellipsoid(Vector3(r, r * 1.15, r),
				Callable(), 0.7)), Mat.glow(SILK, 0.15, {"base_color": SILK, "team_glow": "emission", "team_color": team,
				"emission_color": team, "fresnel_glow": 1.2, "roughness": 0.6, "clearcoat": 0.0}),
				eggs[i][0] + Vector3(0, r * 0.95, 0))
		root.add_motion(e, "pulse", 0.04, 1.6, i * 1.1)

	# A row of glowing eyes in the rock face: the lair is watching.
	for e in [[-0.13, 0.42, 0.13], [0.13, 0.42, 0.13], [-0.32, 0.35, 0.09], [0.32, 0.35, 0.09],
			[-0.07, 0.6, 0.07], [0.07, 0.6, 0.07]]:
		var a: float = -PI * 0.5 + e[0] * 0.9
		var r := _lathe_radius(rock, e[1]) * 0.98
		_part(root, _mesh("nest_eye_%s" % e[2], func(): return Kit.ellipsoid(Vector3.ONE * e[2],
				Callable(), 1.0, 6, 8)), Mat.team_glow(team, 3.0), Vector3(cos(a) * r, e[1], sin(a) * r))
	_pebbles(root, 2.1, 10, 4, stone)
	return root


## Neutral tunnel entrance: a low rocky ring around a dark shaft, no team
## colour. `radius` is the sim footprint radius.
static func burrow(radius: float) -> Node3D:
	var root := Prop.new()
	root.name = "Burrow"
	var stone := Mat.matte(STONE.darkened(0.15), {"mottle_scale": 2.0, "mottling": 0.35})
	var dirt := Mat.matte(DIRT_DARK, {"mottle_scale": 3.0})
	var hole := Mat.matte(HOLE, {"rim": 0.0, "paint_gradient": 0.0})
	var lip := PackedVector2Array([Vector2(radius, 0), Vector2(radius * 0.95, 0.25),
		Vector2(radius * 0.75, 0.5), Vector2(radius * 0.55, 0.45), Vector2(radius * 0.5, 0.2)])
	_part(root, _mesh("burrow_lip_%s" % radius, func(): return Kit.lathe(lip, 22, 0.22, 21)), dirt,
			Vector3.ZERO)
	# Flat dark disc slightly above ground: the shaft, without going below y=0.
	_part(root, _mesh("burrow_shaft_%s" % radius, func(): return Kit.ellipsoid(
			Vector3(radius * 0.56, 0.02, radius * 0.56), Callable(), 1.0)), hole, Vector3(0, 0.12, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 7:
		var a := float(i) / 7 * TAU + rng.randf() * 0.4
		var r := rng.randf_range(0.18, 0.32) * radius / 1.5
		var rock := _part(root, _mesh("pebble", func(): return Kit.ellipsoid(Vector3(1, 0.6, 0.85),
				Callable(), 0.6, 6, 8)), stone,
				Vector3(cos(a), 0, sin(a)) * radius * 0.78 + Vector3(0, r * 0.55, 0))
		rock.basis = Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * r)
	return root


static func food_node() -> Node3D:
	var root := Prop.new()
	root.name = "FoodNode"
	var leaf_m := Mat.matte(Color(0.3, 0.55, 0.16), {"roughness": 0.55, "specular": 0.4, "rim": 0.45,
			"band_freq": 9.0, "band_axis": Vector3(1, 0, 0), "band_strength": 0.15})
	var berry_m := Mat.chitin(Color(0.62, 0.08, 0.18), Color.WHITE, 0.0,
			{"roughness": 0.15, "clearcoat": 1.0, "mottling": 0.08, "rim": 0.5, "rim_tint": 0.7})
	var berry2_m := Mat.chitin(Color(0.38, 0.12, 0.45), Color.WHITE, 0.0,
			{"roughness": 0.15, "clearcoat": 1.0, "mottling": 0.08, "rim": 0.5, "rim_tint": 0.7})
	var seed_m := Mat.matte(Color(0.82, 0.66, 0.38), {"roughness": 0.5, "rim": 0.4})
	var honey_m := Mat.glow(Color(1.0, 0.65, 0.15), 0.5, {"base_color": Color(0.9, 0.55, 0.1),
			"fresnel_glow": 1.5})

	for l in [[0.0, 1.0], [2.3, 0.8], [4.2, 0.75]]:
		var leaf := _part(root, _mesh("food_leaf", func(): return _leaf(1.0, 0.5)), leaf_m,
				Vector3(0, 0.03, 0))
		leaf.basis = Basis(Vector3.UP, l[0]).scaled(Vector3.ONE * l[1])
	var berries := [[Vector3(0, 0.3, 0), 0.3, 0], [Vector3(0.38, 0.22, 0.12), 0.22, 1],
		[Vector3(-0.3, 0.22, 0.2), 0.24, 0], [Vector3(0.05, 0.2, -0.38), 0.2, 1],
		[Vector3(0.12, 0.6, 0.05), 0.2, 0], [Vector3(-0.2, 0.48, -0.15), 0.18, 1]]
	for b in berries:
		_part(root, _mesh("berry_%s" % b[1], func(): return Kit.ellipsoid(Vector3.ONE * b[1])),
				berry_m if b[2] == 0 else berry2_m, b[0])
	for i in 7:
		var a := float(i) / 7 * TAU
		var s := _part(root, _mesh("seed", func(): return Kit.ellipsoid(Vector3(0.08, 0.06, 0.14))), seed_m,
				Vector3(cos(a) * 0.62, 0.08, sin(a) * 0.62))
		s.basis = Basis(Vector3.UP, a * 1.7).rotated(Vector3.FORWARD, 0.3)
	var drop := _part(root, _mesh("honey", func(): return Kit.ellipsoid(Vector3(0.14, 0.18, 0.14),
			func(t: float) -> float: return 0.6 + 0.4 * t)), honey_m, Vector3(0.5, 0.18, -0.35))
	drop.basis = Basis(Vector3.RIGHT, -PI * 0.5)
	root.add_motion(drop, "pulse", 0.05, 2.5)
	return root


static func minerals_node() -> Node3D:
	var root := Prop.new()
	root.name = "MineralsNode"
	var stone := Mat.matte(STONE.darkened(0.1), {"mottle_scale": 3.0})
	var crystal := Mat.glow(Color(0.2, 0.65, 1.0), 0.3, {"base_color": Color(0.08, 0.4, 0.8),
			"fresnel_glow": 0.9, "roughness": 0.08, "rim": 0.6, "mottling": 0.15})
	var rock := PackedVector2Array([Vector2(1.0, 0), Vector2(0.95, 0.15), Vector2(0.7, 0.35),
		Vector2(0.3, 0.45), Vector2(0.0, 0.48)])
	_part(root, _mesh("min_rock", func(): return Kit.lathe(rock, 16, 0.3, 12)), stone, Vector3.ZERO)
	var shards := [[Vector3(0, 0.2, 0), 0.2, 1.25, 0.0, 0.0], [Vector3(0.32, 0.15, 0.1), 0.14, 0.8, 0.5, 0.0],
		[Vector3(-0.3, 0.15, 0.15), 0.15, 0.9, -0.45, 0.3], [Vector3(0.05, 0.15, -0.35), 0.13, 0.7, 0.2, -0.55],
		[Vector3(-0.15, 0.12, 0.45), 0.11, 0.55, -0.2, 0.6], [Vector3(0.5, 0.05, -0.3), 0.09, 0.4, 0.7, -0.5]]
	for i in shards.size():
		var s: Array = shards[i]
		var c := _part(root, _mesh("crystal_%d" % i, func(): return Kit.crystal(s[1] * 1.3, s[2] * 1.3, 6)), crystal,
				s[0])
		c.basis = Basis(Vector3.BACK, -s[3]) * Basis(Vector3.RIGHT, s[4]) * Basis(Vector3.UP, i * 0.7)
	var light := OmniLight3D.new()
	light.light_color = Color(0.35, 0.75, 1.0)
	light.light_energy = 0.8
	light.omni_range = 2.5
	light.position = Vector3(0, 0.9, 0)
	root.add_child(light)
	return root


# --- pieces ---

## Curved tusk/horn rising from the ground, bending away along -Z then up.
static func _horn(sx: float, h: float, r: float) -> ArrayMesh:
	var path := Kit.smooth_path(PackedVector3Array([Vector3.ZERO, Vector3(sx * 0.05, h * 0.45, -0.12),
			Vector3(sx * 0.02, h * 0.85, -0.05), Vector3(-sx * 0.1, h, 0.15)]),
			PackedFloat32Array([r, r * 0.8, r * 0.45, 0.01]), 4)
	return Kit.tube(path[0], path[1], 9)


## Horizontal ring (terrace band) around +Y.
static func _ring_xz(radius: float, r: float) -> ArrayMesh:
	var pts := PackedVector3Array()
	var rs := PackedFloat32Array()
	for i in 33:
		var a := -float(i) / 32 * TAU
		pts.append(Vector3(cos(a) * radius, 0, sin(a) * radius))
		rs.append(r)
	return Kit.tube(pts, rs, 6, 0.7, false, false)


## Chitin rib hugging a lathe profile on the +X side, ending in a hook.
static func _rib(profile: PackedVector2Array) -> ArrayMesh:
	var ctrl := PackedVector3Array()
	var rs := PackedFloat32Array()
	for y in [0.17, 0.6, 1.05, 1.45, 1.8]:
		ctrl.append(Vector3(_lathe_radius(profile, y) + 0.08, y, 0))
		rs.append(lerpf(0.17, 0.08, y / 1.8))
	ctrl.append(ctrl[4] + Vector3(0.25, 0.35, 0))
	rs.append(0.015)
	var path := Kit.smooth_path(ctrl, rs, 4)
	return Kit.tube(path[0], path[1], 8)


## Flat half-ellipse in the XY plane facing -Z (doorways). Kept above y=0
## so the model's AABB, used for health bar height, starts at the ground.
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


## Half-ring arch standing in the XY plane.
static func _arch(w: float, h: float, r: float) -> ArrayMesh:
	var pts := PackedVector3Array()
	var rs := PackedFloat32Array()
	for i in 13:
		var a := float(i) / 12 * PI
		pts.append(Vector3(cos(a) * w, sin(a) * h, 0))
		rs.append(r * (1.0 + 0.3 * sin(a)))
	return Kit.tube(pts, rs, 8)


## Flat pointed leaf in the XZ plane with a raised midrib.
static func _leaf(length: float, width: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.create_from(Kit.ellipsoid(Vector3(width, 0.035, length),
			func(t: float) -> float: return pow(sin(t * PI), 0.4) * (0.75 + 0.25 * t), 0.75, 12, 12), 0)
	st.append_from(Kit.tube(PackedVector3Array([Vector3(0, 0.03, length * 0.95),
			Vector3(0, 0.04, -length * 0.85)]), PackedFloat32Array([0.025, 0.008]), 5, 0.85), 0,
			Transform3D.IDENTITY)
	return st.commit()


static func _pebbles(root: Node3D, ring: float, count: int, seed: int, mat: Material) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for i in count:
		var a := rng.randf() * TAU
		var d := ring + rng.randf_range(-0.15, 0.35)
		var r := rng.randf_range(0.07, 0.18)
		var p := _part(root, _mesh("pebble", func(): return Kit.ellipsoid(Vector3(1, 0.6, 0.85), Callable(),
				0.6, 6, 8)), mat, Vector3(cos(a) * d, r * 0.3, sin(a) * d))
		p.basis = Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * r)


## Radius of a lathe profile at height y (linear between profile points).
static func _lathe_radius(profile: PackedVector2Array, y: float) -> float:
	for i in profile.size() - 1:
		var a := profile[i]
		var b := profile[i + 1]
		if y >= a.y and y <= b.y and b.y > a.y:
			return lerpf(a.x, b.x, (y - a.y) / (b.y - a.y))
	return profile[0].x


static func _part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi, true)
	return mi


static func _mesh(key: String, make: Callable) -> Mesh:
	if not _meshes.has(key):
		_meshes[key] = make.call()
	return _meshes[key]
