## Placeholder 3D visuals for placed map objects and sim entities: chunky,
## readable primitives in player colours. Shared by the map editor and the
## playtest. When the client's model library lands, swap make_unit/building
## for it; everything else (rings, camps, regions) stays editor-only.
extends RefCounted

const ThemeProps = preload("res://scripts/map_theme/props.gd")
const Theme_ = preload("res://editor/ui/editor_theme.gd")

const CAMP_COLORS: Array[Color] = [Color("#58c25a"), Color("#e0a032"), Color("#e0503a")]
const FOOD_COLOR := Color("#e06a3a")
const MINERAL_COLOR := Color("#5ed0e6")

static var _mats: Dictionary = {}


static func mat(color: Color, unshaded: bool = false, emission: float = 0.0) -> StandardMaterial3D:
	var key := "%s/%s/%s" % [color.to_html(), unshaded, emission]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.55
	if color.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	_mats[key] = m
	return m


static func _mesh(mesh: Mesh, color: Color, pos: Vector3 = Vector3.ZERO, scale_v: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat(color)
	mi.position = pos
	mi.scale = scale_v
	return mi


static func sphere(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 16
	s.rings = 8
	return s


static func cyl(top: float, bottom: float, h: float, sides: int = 12) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = sides
	c.rings = 1
	return c


static func ring(radius: float, width: float, color: Color, glow: bool = true) -> MeshInstance3D:
	var t := TorusMesh.new()
	t.inner_radius = maxf(radius - width, 0.01)
	t.outer_radius = radius
	t.rings = 48
	t.ring_segments = 6
	var mi := MeshInstance3D.new()
	mi.mesh = t
	mi.scale = Vector3(1, 0.25, 1)
	mi.material_override = mat(color, true, 0.0) if glow else mat(color)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## An insect-ish unit: abdomen, thorax, head, scaled to its radius.
static func make_unit(radius: float, color: Color, flying: bool = false, worker: bool = false) -> Node3D:
	var root := Node3D.new()
	var r := maxf(radius, 0.25)
	var body := Node3D.new()
	body.name = "Body"
	root.add_child(body)
	var lift := r * 0.55 + (2.2 if flying else 0.0)
	var dark := color.darkened(0.35)
	body.add_child(_mesh(sphere(r * 0.62), dark, Vector3(-r * 0.75, lift + r * 0.12, 0), Vector3(1.35, 0.9, 1.0)))
	body.add_child(_mesh(sphere(r * 0.42), color, Vector3(0, lift, 0)))
	body.add_child(_mesh(sphere(r * 0.36), color.lightened(0.15), Vector3(r * 0.62, lift + r * 0.08, 0)))
	if worker:
		body.add_child(_mesh(sphere(r * 0.16), Color("#e8d8a0"), Vector3(r * 0.95, lift, 0)))
	# Legs as thin dark bars so the silhouette reads as a bug from above.
	for i in 3:
		var leg := _mesh(cyl(r * 0.05, r * 0.05, r * 2.0, 4), color.darkened(0.6),
			Vector3(r * (0.35 - i * 0.35), lift - r * 0.18, 0))
		leg.rotation = Vector3(PI / 2, 0, 0)
		body.add_child(leg)
	if flying:
		for side in [-1, 1]:
			var wing := _mesh(BoxMesh.new(), Color(0.9, 0.95, 1.0, 0.45), Vector3(-r * 0.1, lift + r * 0.35, side * r * 0.7),
				Vector3(r * 1.1, 0.02, r * 0.9))
			body.add_child(wing)
		var shadow := _mesh(cyl(r * 0.8, r * 0.8, 0.02, 16), Color(0, 0, 0, 0.35), Vector3(0, 0.04, 0))
		root.add_child(shadow)
	return root


static func make_building(radius: float, color: Color, tags: Array = []) -> Node3D:
	var root := Node3D.new()
	var r := maxf(radius, 0.8)
	if tags.has("tunnel"):
		root.add_child(_mesh(cyl(r * 0.95, r * 1.15, 0.5, 20), Color("#6a5238"), Vector3(0, 0.15, 0)))
		root.add_child(_mesh(cyl(r * 0.62, r * 0.62, 0.06, 20), Color("#120d09"), Vector3(0, 0.42, 0)))
		for i in 6:
			var a := TAU * i / 6.0
			root.add_child(_mesh(sphere(r * 0.18), Color("#8a7350"), Vector3(cos(a) * r * 0.9, 0.42, sin(a) * r * 0.9)))
		return root
	var h := r * 1.1
	root.add_child(_mesh(cyl(r * 0.85, r, h * 0.55, 8), color.darkened(0.25), Vector3(0, h * 0.275, 0)))
	root.add_child(_mesh(cyl(0.0, r * 0.9, h * 0.75, 8), color, Vector3(0, h * 0.55 + h * 0.375, 0)))
	root.add_child(_mesh(cyl(r * 0.3, r * 0.34, 0.1, 12), Color("#1a120c"), Vector3(r * 0.86, h * 0.18, 0), Vector3(1, 1, 1)))
	return root


static func make_resource(kind: String, amount: int) -> Node3D:
	var root := Node3D.new()
	var s := clampf(0.7 + amount / 4000.0, 0.7, 1.4)
	if kind == "minerals":
		var offsets := [Vector3(0, 0, 0), Vector3(0.55, 0, 0.3), Vector3(-0.45, 0, 0.4), Vector3(0.1, 0, -0.55)]
		for i in offsets.size():
			var h: float = [1.6, 1.1, 0.9, 1.2][i] * s
			var c := _mesh(cyl(0.0, 0.32 * s, h, 5), MINERAL_COLOR, offsets[i] * s + Vector3(0, h / 2.0, 0))
			c.rotation = Vector3(0.15 * (i - 1.5), i * 0.9, 0.1 * i)
			c.material_override = mat(MINERAL_COLOR, false, 0.35)
			root.add_child(c)
	else:
		# Food: a heap of seeds and berries.
		var pts := [Vector3(0, 0.35, 0), Vector3(0.5, 0.28, 0.2), Vector3(-0.4, 0.28, 0.35), Vector3(0.1, 0.25, -0.5),
			Vector3(-0.35, 0.22, -0.3), Vector3(0.2, 0.7, 0.05)]
		for i in pts.size():
			var col := FOOD_COLOR if i % 2 == 0 else Color("#e8c25a")
			root.add_child(_mesh(sphere(0.32 * s), col, pts[i] * s, Vector3(1, 0.85, 1)))
	return root


static func make_doodad(kind: String, scale_f: float) -> Node3D:
	var root := Node3D.new()
	match kind:
		"pebble":
			root.add_child(_mesh(sphere(0.6), Color("#8d8a84"), Vector3(0, 0.25, 0), Vector3(1.3, 0.6, 1.0)))
			root.add_child(_mesh(sphere(0.35), Color("#9e9b95"), Vector3(0.6, 0.15, 0.3), Vector3(1.2, 0.6, 1.0)))
		"grass_tuft":
			for i in 7:
				var a := TAU * i / 7.0
				var blade := _mesh(cyl(0.0, 0.08, 1.2, 4), Color("#5f9a3a").lightened(0.05 * (i % 3)),
					Vector3(cos(a) * 0.25, 0.55, sin(a) * 0.25))
				blade.rotation = Vector3(sin(a) * 0.35, 0, -cos(a) * 0.35)
				root.add_child(blade)
		"mushroom":
			root.add_child(_mesh(cyl(0.16, 0.2, 0.9, 10), Color("#efe6d2"), Vector3(0, 0.45, 0)))
			root.add_child(_mesh(sphere(0.6), Color("#c8452f"), Vector3(0, 0.95, 0), Vector3(1, 0.5, 1)))
		"twig":
			var t := _mesh(cyl(0.07, 0.09, 3.0, 6), Color("#6e5033"), Vector3(0, 0.1, 0))
			t.rotation = Vector3(0, 0, PI / 2)
			root.add_child(t)
			var b := _mesh(cyl(0.04, 0.06, 1.0, 6), Color("#6e5033"), Vector3(0.6, 0.15, 0.3))
			b.rotation = Vector3(PI / 2.6, 0, PI / 2)
			root.add_child(b)
		"acorn":
			root.add_child(_mesh(sphere(0.45), Color("#9a6a35"), Vector3(0, 0.45, 0), Vector3(1, 1.2, 1)))
			root.add_child(_mesh(sphere(0.47), Color("#5e4326"), Vector3(0, 0.78, 0), Vector3(1, 0.5, 1)))
		"clover":
			for i in 3:
				var a := TAU * i / 3.0
				root.add_child(_mesh(cyl(0.38, 0.38, 0.04, 12), Color("#4f9a3f"), Vector3(cos(a) * 0.35, 0.35, sin(a) * 0.35)))
			root.add_child(_mesh(cyl(0.03, 0.03, 0.35, 4), Color("#3f7a30"), Vector3(0, 0.17, 0)))
		"dry_leaf":
			var leaf := _mesh(sphere(0.9), Color("#b8782e"), Vector3(0, 0.08, 0), Vector3(1.5, 0.06, 0.7))
			root.add_child(leaf)
		_:
			# Map-theme props (stalactites, crystals, eggs, ...); grey box if unknown.
			var prop: Node3D = ThemeProps.make(kind)
			root.add_child(prop if prop != null else _mesh(BoxMesh.new(), Color("#8a8a8a"), Vector3(0, 0.3, 0), Vector3(0.6, 0.6, 0.6)))
	root.scale = Vector3.ONE * scale_f
	return root


static func make_start(player: int) -> Node3D:
	var root := Node3D.new()
	var col := Theme_.player_color(player)
	root.add_child(_mesh(cyl(0.06, 0.08, 4.0, 6), Color("#d8d2c0"), Vector3(0, 2.0, 0)))
	var flag := _mesh(BoxMesh.new(), col, Vector3(0.75, 3.4, 0), Vector3(1.4, 0.9, 0.06))
	flag.material_override = mat(col, false, 0.25)
	root.add_child(flag)
	var r := ring(3.2, 0.25, Color(col, 0.9))
	r.position.y = 0.12
	root.add_child(r)
	return root


static func make_camp(guard_radius: float, level: int) -> Node3D:
	var root := Node3D.new()
	var col := CAMP_COLORS[clampi(level - 1, 0, 2)]
	var r := ring(guard_radius, 0.18, Color(col, 0.85))
	r.position.y = 0.15
	root.add_child(r)
	var marker := _mesh(sphere(0.35), col, Vector3(0, 0.3, 0))
	marker.material_override = mat(col, true)
	root.add_child(marker)
	return root


static func make_region(w: float, h: float) -> Node3D:
	var root := Node3D.new()
	var box := _mesh(BoxMesh.new(), Color(0.35, 0.65, 1.0, 0.12), Vector3(w / 2.0, 1.0, h / 2.0), Vector3(w, 2.0, h))
	box.material_override = mat(Color(0.35, 0.65, 1.0, 0.12), true)
	box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(box)
	for e in [[Vector3(w / 2, 0.1, 0), Vector3(w, 0.1, 0.12)], [Vector3(w / 2, 0.1, h), Vector3(w, 0.1, 0.12)],
			[Vector3(0, 0.1, h / 2), Vector3(0.12, 0.1, h)], [Vector3(w, 0.1, h / 2), Vector3(0.12, 0.1, h)]]:
		var edge := _mesh(BoxMesh.new(), Color("#5aa8ff"), e[0], e[1])
		edge.material_override = mat(Color("#5aa8ff"), true)
		root.add_child(edge)
	return root


## Selection ring sized for an object.
static func make_selection(radius: float) -> MeshInstance3D:
	var r := ring(radius + 0.35, 0.16, Color("#7dff8a"))
	r.position.y = 0.1
	r.name = "Selection"
	return r
