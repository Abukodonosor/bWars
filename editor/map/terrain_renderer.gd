## Renders a MapData's terrain: heightmap meshes in 16x16-cell chunks (so a
## brush dab rebuilds only the chunks it touched), terrain colours blended per
## vertex, translucent water over water cells, an optional cell grid and a
## brush ring drawn by the shader so it hugs the ground.
## Shared by the map editor and the playtest, so both show the same ground.
extends Node3D

const MapData = preload("res://sim/map_data.gd")
const ThemePattern = preload("res://scripts/map_theme/theme_pattern.gd")
const GroundSplat = preload("ground_splat.gd")

const CHUNK := 16
## World height of open water (rivers and lakes carved below it).
const WATER_LEVEL := -0.05

const TERRAIN_SHADER := """
shader_type spatial;
render_mode cull_back;
uniform bool show_grid = false;
uniform float cell_size = 2.0;
uniform vec3 brush_pos = vec3(-1000.0);
uniform float brush_radius = 0.0;
uniform vec4 brush_color : source_color = vec4(1.0, 0.75, 0.3, 1.0);
uniform vec2 map_size = vec2(128.0);
varying vec3 world_pos;
varying float slope;
//THEME_UNIFORMS

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
//GROUND_UNIFORMS

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	slope = 1.0 - NORMAL.y;
//GROUND_VERTEX
}

void fragment() {
	// Vertex colours are authored in sRGB (the map file's hex colours).
	vec3 base = pow(COLOR.rgb, vec3(2.2));
	// Two octaves of value noise break up flat vertex colours like a painted texture.
	float n = vnoise(world_pos.xz * 1.7) * 0.6 + vnoise(world_pos.xz * 6.0) * 0.4;
	// The ground is a backdrop: darker, desaturated earth so yellow and
	// bright units read on it. Big moss/earth patches add variation.
	float lum = dot(base, vec3(0.299, 0.587, 0.114));
	base = mix(vec3(lum), base, 0.55) * 0.72;
	float moss = vnoise(world_pos.xz * 0.22);
	base *= mix(vec3(1.0, 0.94, 0.86), vec3(0.86, 0.98, 0.84), moss);
	base *= 0.8 + 0.3 * n;
	// Cliffs read as bare earth.
	base = mix(base, vec3(0.11, 0.08, 0.055), smoothstep(0.3, 0.65, slope));
//THEME_APPLY
//GROUND_APPLY
	vec2 edge = min(world_pos.xz, map_size - world_pos.xz);
	base *= mix(0.55, 1.0, smoothstep(0.0, 3.0, min(edge.x, edge.y)));
	if (show_grid) {
		vec2 g = abs(fract(world_pos.xz / cell_size + 0.5) - 0.5) / fwidth(world_pos.xz / cell_size);
		float line = 1.0 - min(min(g.x, g.y), 1.0);
		base = mix(base, vec3(0.0), line * 0.35);
	}
	if (brush_radius > 0.0) {
		float d = distance(world_pos.xz, brush_pos.xz);
		float w = fwidth(d) * 1.5;
		float ring = smoothstep(brush_radius - w * 2.0, brush_radius - w, d) - smoothstep(brush_radius, brush_radius + w, d);
		float inner = (1.0 - smoothstep(0.0, brush_radius, d)) * 0.12;
		base = mix(base, brush_color.rgb, clamp(ring * 0.95 + inner, 0.0, 1.0));
		EMISSION = brush_color.rgb * ring * 0.6;
	}
	ALBEDO = base;
	ROUGHNESS = rough;
	SPECULAR = 0.2;
}
"""

const WATER_SHADER := """
shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_always;
uniform vec4 deep : source_color = vec4(0.07, 0.19, 0.27, 0.86);
uniform vec4 shallow : source_color = vec4(0.22, 0.42, 0.48, 0.7);
varying vec3 world_pos;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
void vertex() { world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float t = TIME * 0.35;
	float n = vnoise(world_pos.xz * 0.45 + vec2(t, t * 0.6)) * 0.6 + vnoise(world_pos.xz * 1.3 - vec2(t * 0.8, t)) * 0.4;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec4 c = mix(deep, shallow, n * 0.35 + fres * 0.35);
	ALBEDO = c.rgb;
	ALPHA = c.a;
	ROUGHNESS = 0.05 + n * 0.1;
	SPECULAR = 0.8;
}
"""

var map: MapData
var show_grid := false:
	set(v):
		show_grid = v
		_terrain_mat.set_shader_parameter("show_grid", v)

var _terrain_mat := ShaderMaterial.new()
var _water_mat := ShaderMaterial.new()
## Vector2i chunk -> {"terrain": MeshInstance3D, "water": MeshInstance3D}
var _chunks: Dictionary = {}
var _colors: Array[Color] = []
var _water: Array[bool] = []
## Ground splat detail per terrain type (ground_splat.gd).
var _splat: Array = []


func _init() -> void:
	var s := Shader.new()
	s.code = TERRAIN_SHADER.replace("//THEME_UNIFORMS", ThemePattern.UNIFORMS).replace("//THEME_APPLY", ThemePattern.APPLY) \
		.replace("//GROUND_UNIFORMS", GroundSplat.UNIFORMS).replace("//GROUND_VERTEX", GroundSplat.VERTEX) \
		.replace("//GROUND_APPLY", GroundSplat.APPLY)
	_terrain_mat.shader = s
	var w := Shader.new()
	w.code = WATER_SHADER
	_water_mat.shader = w


## Ground layer detail: 0 none (Low), 1 some, 2 all (ground_splat.gd).
func set_ground_detail(level: int) -> void:
	_terrain_mat.set_shader_parameter("ground_detail", level)


## Map theme look (client/scripts/map_theme): pattern id, tint, wetness 0..1.
func set_theme_pattern(pattern: int, tint: Color, wet: float) -> void:
	_terrain_mat.set_shader_parameter("theme_pattern", pattern)
	_terrain_mat.set_shader_parameter("theme_tint", Vector3(tint.r, tint.g, tint.b))
	_terrain_mat.set_shader_parameter("theme_wet", wet)


## Underground floor / wall brightness (theme floor_gain, wall_gain).
func set_theme_gain(floor_gain: float, wall_gain: float) -> void:
	_terrain_mat.set_shader_parameter("theme_floor_gain", floor_gain)
	_terrain_mat.set_shader_parameter("theme_wall_gain", wall_gain)


func set_map(m: MapData) -> void:
	map = m
	for c: Dictionary in _chunks.values():
		c["terrain"].queue_free()
		c["water"].queue_free()
	_chunks.clear()
	_refresh_palette()
	_terrain_mat.set_shader_parameter("cell_size", map.cell_size)
	_terrain_mat.set_shader_parameter("map_size", map.world_size())
	rebuild_rect(Rect2i(0, 0, map.width, map.height))


func set_brush(pos: Vector3, radius: float, color: Color = Color(1.0, 0.75, 0.3)) -> void:
	_terrain_mat.set_shader_parameter("brush_pos", pos)
	_terrain_mat.set_shader_parameter("brush_radius", radius)
	_terrain_mat.set_shader_parameter("brush_color", color)


func hide_brush() -> void:
	_terrain_mat.set_shader_parameter("brush_radius", 0.0)


func _refresh_palette() -> void:
	_colors.clear()
	_water.clear()
	_splat = GroundSplat.palette(map.terrain_types)
	for t in map.terrain_types:
		var c := Color(str(t.get("color", "#808080")))
		# Solid no-ground terrain (rock walls, chasms) says liquid false.
		var water := not (t.get("pathing", []) as Array).has("ground") and bool(t.get("liquid", true))
		# The palette colour of water is for the minimap; the ground under
		# the water sheet reads as a muddy bed.
		_colors.append(c.lerp(Color("#7a6648"), 0.7) if water else c)
		_water.append(water)


## Rebuilds the chunks overlapping a cell rect (vertex rects work too: the
## rect is grown by one so shared edge vertices stay in sync).
func rebuild_rect(cells: Rect2i) -> void:
	if map == null:
		return
	if _colors.size() != map.terrain_types.size():
		_refresh_palette()
	var grown := cells.grow(1)
	var c0 := Vector2i(maxi(0, grown.position.x) / CHUNK, maxi(0, grown.position.y) / CHUNK)
	var c1 := Vector2i(mini(map.width - 1, grown.end.x) / CHUNK, mini(map.height - 1, grown.end.y) / CHUNK)
	for cy in range(c0.y, c1.y + 1):
		for cx in range(c0.x, c1.x + 1):
			_build_chunk(Vector2i(cx, cy))


func rebuild_all() -> void:
	_refresh_palette()
	rebuild_rect(Rect2i(0, 0, map.width, map.height))


func _vertex_color(x: int, y: int) -> Color:
	# Average of the up-to-four cells sharing this vertex: soft terrain blends.
	var c := Color(0, 0, 0)
	var n := 0
	for oy in [-1, 0]:
		for ox in [-1, 0]:
			var cx: int = x + ox
			var cy: int = y + oy
			if cx >= 0 and cy >= 0 and cx < map.width and cy < map.height:
				c += _colors[map.terrain[cy * map.width + cx]]
				n += 1
	return c / maxf(n, 1)


func _pos(x: int, y: int) -> Vector3:
	return Vector3(x * map.cell_size, map.heights[y * (map.width + 1) + x] * map.height_scale, y * map.cell_size)


func _normal(x: int, y: int) -> Vector3:
	var w := map.width
	var hl := map.heights[y * (w + 1) + maxi(x - 1, 0)] * map.height_scale
	var hr := map.heights[y * (w + 1) + mini(x + 1, w)] * map.height_scale
	var hu := map.heights[maxi(y - 1, 0) * (w + 1) + x] * map.height_scale
	var hd := map.heights[mini(y + 1, map.height) * (w + 1) + x] * map.height_scale
	return Vector3(hl - hr, 2.0 * map.cell_size, hu - hd).normalized()


func _build_chunk(key: Vector2i) -> void:
	var x0 := key.x * CHUNK
	var y0 := key.y * CHUNK
	var x1 := mini(x0 + CHUNK, map.width)
	var y1 := mini(y0 + CHUNK, map.height)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var c0 := PackedFloat32Array()
	var c1 := PackedFloat32Array()
	var idx := PackedInt32Array()
	var cols := x1 - x0 + 1
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			verts.append(_pos(x, y))
			normals.append(_normal(x, y))
			colors.append(_vertex_color(x, y))
			GroundSplat.append_vertex(map, _splat, x, y, c0, c1)
	for y in range(y1 - y0):
		for x in range(x1 - x0):
			var a := y * cols + x
			# Split each quad along the diagonal that matches the slope better.
			var h00 := verts[a].y
			var h11 := verts[a + cols + 1].y
			var h10 := verts[a + 1].y
			var h01 := verts[a + cols].y
			if absf(h00 - h11) < absf(h10 - h01):
				idx.append_array([a, a + 1, a + cols + 1, a, a + cols + 1, a + cols])
			else:
				idx.append_array([a, a + 1, a + cols, a + 1, a + cols + 1, a + cols])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_CUSTOM0] = c0
	arrays[Mesh.ARRAY_CUSTOM1] = c1
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, GroundSplat.FORMAT)
	mesh.surface_set_material(0, _terrain_mat)
	var entry: Dictionary = _chunks.get(key, {})
	if entry.is_empty():
		var mi := MeshInstance3D.new()
		var wi := MeshInstance3D.new()
		wi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		add_child(wi)
		entry = {"terrain": mi, "water": wi}
		_chunks[key] = entry
	entry["terrain"].mesh = mesh
	entry["water"].mesh = _water_mesh(x0, y0, x1, y1)


## Water is a level sheet like WC3's: at WATER_LEVEL where the bed dips
## below it, so shorelines fall where the bank rises through the surface. The
## mask is grown by one cell so the sheet tucks under the bank instead of
## ending in a visible cell edge. Water painted above the level shows as a
## dry, muddy bed until it is lowered, as in WC3.
func _water_mesh(x0: int, y0: int, x1: int, y1: int) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var any := false
	var cs := map.cell_size
	for y in range(y0, y1):
		for x in range(x0, x1):
			var level := _water_level(x, y)
			if is_nan(level):
				for n: Vector2i in [Vector2i(x - 1, y), Vector2i(x + 1, y), Vector2i(x, y - 1), Vector2i(x, y + 1),
						Vector2i(x - 1, y - 1), Vector2i(x + 1, y + 1), Vector2i(x - 1, y + 1), Vector2i(x + 1, y - 1)]:
					var nl := _water_level(n.x, n.y)
					if not is_nan(nl):
						level = nl if is_nan(level) else maxf(level, nl)
				if is_nan(level) or _min_corner(x, y) >= level:
					continue
			any = true
			st.set_normal(Vector3.UP)
			for c: Vector2 in [Vector2(x, y), Vector2(x + 1, y), Vector2(x + 1, y + 1), Vector2(x, y), Vector2(x + 1, y + 1), Vector2(x, y + 1)]:
				st.add_vertex(Vector3(c.x * cs, level, c.y * cs))
	if not any:
		return null
	var mesh := st.commit()
	mesh.surface_set_material(0, _water_mat)
	return mesh


func _min_corner(x: int, y: int) -> float:
	var lo := INF
	for v: Vector2i in [Vector2i(x, y), Vector2i(x + 1, y), Vector2i(x, y + 1), Vector2i(x + 1, y + 1)]:
		lo = minf(lo, map.heights[v.y * (map.width + 1) + v.x] * map.height_scale)
	return lo


## Surface height of a water cell, or NAN if the cell is not water.
func _water_level(x: int, y: int) -> float:
	if x < 0 or y < 0 or x >= map.width or y >= map.height or not _water[map.terrain[y * map.width + x]]:
		return NAN
	return WATER_LEVEL if _min_corner(x, y) < WATER_LEVEL else NAN


## Ground point under a ray, marching the heightfield then refining. Returns
## null when the ray misses the map.
func raycast(origin: Vector3, dir: Vector3) -> Variant:
	if map == null or dir.y >= 0.0:
		return null
	var step := map.cell_size * 0.4
	var max_t := 2000.0
	var t := 0.0
	# Skip down to just above the highest possible terrain.
	var top := float(MapData.MAX_HEIGHT) * map.height_scale
	if origin.y > top:
		t = (origin.y - top) / -dir.y
	var prev_t := t
	while t < max_t:
		var p := origin + dir * t
		var ground := _ground(p)
		if p.y <= ground:
			var lo := prev_t
			var hi := t
			for i in 12:
				var mid := (lo + hi) * 0.5
				var q := origin + dir * mid
				if q.y <= _ground(q):
					hi = mid
				else:
					lo = mid
			var hit := origin + dir * hi
			if not map.contains(Vector2(hit.x, hit.z)):
				return null
			return hit
		prev_t = t
		t += step
	return null


func _ground(p: Vector3) -> float:
	var q := Vector2(p.x, p.z)
	if not map.contains(q):
		return -1000.0
	return map.height_at(q)
