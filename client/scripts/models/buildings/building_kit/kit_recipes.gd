## Palette, species state and the mesh recipes behind building_kit.gd's parts.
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


static func _thatch(profile: PackedVector2Array, count: int, seed_value: int, max_y: float) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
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


static func _spire(height: float, base_r: float, twist: float, seed_value: int) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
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
