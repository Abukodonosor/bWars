## Minimap: terrain colours with hill shading, objects as dots, the camera's
## view as a frame. Click or drag to move the camera. Used by the map editor
## and the playtest.
extends Control

signal jump(world: Vector2)

const MapData = preload("res://sim/map_data.gd")
const ETheme = preload("res://editor/ui/editor_theme.gd")
const Visuals = preload("object_visuals.gd")
const Marks = preload("minimap_marks.gd")

var map: MapData
## Callable() -> Rect2 of the camera's ground footprint.
var view_rect: Callable
## Callable() -> Array of {"pos": Vector2, "color": Color, "size": float}; overrides map objects.
var dots_source: Callable
var _tex: ImageTexture
var _dirty := true
var _dragging := false


func _ready() -> void:
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(200, 200)
	mouse_default_cursor_shape = Control.CURSOR_CROSS
	tooltip_text = "Minimap: click or drag to move the camera"


func set_map(m: MapData) -> void:
	map = m
	_dirty = true
	queue_redraw()


func mark_dirty() -> void:
	_dirty = true


func _process(_delta: float) -> void:
	if _dirty and map != null:
		_dirty = false
		_render()
	queue_redraw()


func _render() -> void:
	var img := terrain_image(map)
	if _tex == null or _tex.get_size() != Vector2(img.get_size()):
		_tex = ImageTexture.create_from_image(img)
	else:
		_tex.update(img)


## One pixel per cell: terrain colour with hill shading. Public so the game
## client's minimap draws the same ground as the editor.
static func terrain_image(m: MapData) -> Image:
	var img := Image.create(m.width, m.height, false, Image.FORMAT_RGB8)
	var colors: Array[Color] = []
	var walls: Array[bool] = []
	for t in m.terrain_types:
		colors.append(Color(str(t.get("color", "#808080"))))
		walls.append(bool(t.get("blocks_vision", false)))
	var light := Vector2(-0.7, -0.7)
	for y in m.height:
		for x in m.width:
			var c := colors[m.terrain[y * m.width + x]]
			var h00 := m.vertex_height(Vector2i(x, y))
			var h11 := m.vertex_height(Vector2i(x + 1, y + 1))
			var h10 := m.vertex_height(Vector2i(x + 1, y))
			var h01 := m.vertex_height(Vector2i(x, y + 1))
			var grad := Vector2((h10 + h11) - (h00 + h01), (h01 + h11) - (h00 + h10)) * m.height_scale
			var shade := clampf(1.0 - grad.dot(light) * 0.35, 0.6, 1.35)
			var elev := clampf((h00 + h11) * 0.5 * m.height_scale * 0.06, -0.2, 0.2)
			var px := (c * shade).lightened(maxf(elev, 0.0)).darkened(maxf(-elev, 0.0))
			if walls[m.terrain[y * m.width + x]]:
				px = c.darkened(0.45)  # flat dark rock: no hill shading on wall tops
			elif _next_to_wall(m, walls, x, y):
				px = px.lightened(0.3)  # bright rim so tunnels read clearly
			img.set_pixel(x, y, px)
	Marks.stamp(img, m.cell_size, m.doodads, m.expansion_sites, m.frames)
	return img


static func _next_to_wall(m: MapData, walls: Array[bool], x: int, y: int) -> bool:
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var n := Vector2i(x, y) + d
		if n.x >= 0 and n.y >= 0 and n.x < m.width and n.y < m.height and walls[m.terrain[n.y * m.width + n.x]]:
			return true
	return false


func _map_rect() -> Rect2:
	if map == null:
		return Rect2()
	var ws := map.world_size()
	var s := minf(size.x / ws.x, size.y / ws.y)
	var r := Rect2(Vector2.ZERO, ws * s)
	r.position = (size - r.size) / 2.0
	return r


func _to_mini(p: Vector2) -> Vector2:
	var r := _map_rect()
	return r.position + p / map.world_size() * r.size


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#121316"))
	if map == null or _tex == null:
		return
	var r := _map_rect()
	draw_texture_rect(_tex, r, false)
	var dots: Array = dots_source.call() if dots_source.is_valid() else _map_dots()
	for d: Dictionary in dots:
		var p := _to_mini(d["pos"])
		var s: float = d.get("size", 2.5)
		draw_rect(Rect2(p - Vector2(s, s), Vector2(s, s) * 2.0), Color.BLACK)
		draw_rect(Rect2(p - Vector2(s, s) + Vector2.ONE * 0.75, Vector2(s, s) * 2.0 - Vector2.ONE * 1.5), d["color"])
	if view_rect.is_valid():
		var vr: Rect2 = view_rect.call()
		if vr.size != Vector2.ZERO:
			var a := _to_mini(vr.position)
			var b := _to_mini(vr.end)
			var frame := Rect2(a, b - a).intersection(r)
			draw_rect(frame, Color(1, 1, 1, 0.9), false, 1.5)
	draw_rect(r, ETheme.BORDER, false, 1.0)


func _map_dots() -> Array:
	var out: Array = []
	for s in map.start_locations:
		out.append({"pos": Vector2(s["x"], s["y"]), "color": ETheme.player_color(int(s["player"])), "size": 4.5})
	for r in map.resources:
		out.append({"pos": Vector2(r["x"], r["y"]), "color": Visuals.MINERAL_COLOR if r["resource"] == "minerals" else Visuals.FOOD_COLOR, "size": 2.5})
	for c in map.creep_camps:
		out.append({"pos": Vector2(c["x"], c["y"]), "color": Visuals.CAMP_COLORS[clampi(int(c.get("level", 1)) - 1, 0, 2)], "size": 3.0})
	for b in map.buildings:
		out.append({"pos": Vector2(b["x"], b["y"]), "color": Color("#e0a050") if b.has("tunnel_id") else ETheme.player_color(int(b.get("owner", -1))), "size": 3.0})
	for u in map.units:
		if not u.has("camp"):
			out.append({"pos": Vector2(u["x"], u["y"]), "color": ETheme.player_color(int(u.get("owner", -1))), "size": 1.8})
	return out


func _gui_input(event: InputEvent) -> void:
	if map == null:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
		if event.pressed:
			_emit_jump(event.position)
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		_emit_jump(event.position)


func _emit_jump(p: Vector2) -> void:
	var r := _map_rect()
	var w := ((p - r.position) / r.size).clamp(Vector2.ZERO, Vector2.ONE) * map.world_size()
	jump.emit(w)
