## Minimap: terrain, resources, buildings, units, and the camera's view.
## Left click/drag moves the camera; right click asks for a move order there.
## The game decides what an order means, so this only emits signals.
extends Control

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Fixed = preload("res://sim/fixed.gd")
const EntityViews = preload("res://scripts/entity_views.gd")

signal camera_focus_requested(world_pos: Vector3)
signal ground_clicked(world_pos: Vector3, button: int)

## World-space rect (x, z) the minimap shows.
var map_rect := Rect2(-60, -60, 120, 120)
var world: World
var camera_rig: Node3D
var local_player := 0
var selected: Array[int] = []
## Map terrain (one pixel per cell, from the editor's minimap); null draws
## the plain demo ground.
var terrain: Texture2D
## Fog of war (FogView): dims explored and blacks out unexplored ground,
## hides what the player cannot see, and draws ghost buildings. Null = none.
var fog: Node

var _dragging := false
## Raid warnings: [{at, from (world 3D), left, total (seconds), big}].
var _raid_pings: Array[Dictionary] = []
## `selected` as a set, refilled each redraw.
var _selected_set: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(196, 196)
	clip_contents = true


func _process(delta: float) -> void:
	_tick_pings(delta)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
			if mb.pressed:
				ground_clicked.emit(to_world(mb.position), MOUSE_BUTTON_LEFT)
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			ground_clicked.emit(to_world(mb.position), MOUSE_BUTTON_RIGHT)
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		camera_focus_requested.emit(to_world(event.position))
		accept_event()


## Raid warning: a pulsing ring on the target and an arrow from where the raid
## comes from, for `seconds` (the warning time). Red-violet for bosses and hazards.
func raid_ping(at: Vector3, from: Vector3, seconds: float, big: bool = false) -> void:
	_raid_pings.append({"at": at, "from": from, "left": maxf(seconds, 3.0), "total": maxf(seconds, 3.0), "big": big})


func _draw_raid_pings() -> void:
	var kept: Array[Dictionary] = []
	var dt := get_process_delta_time()
	for p in _raid_pings:
		p["left"] = float(p["left"]) - dt
		if float(p["left"]) <= 0.0:
			continue
		kept.append(p)
		var col := Color("#d040ff") if bool(p["big"]) else Color("#ff4030")
		var at := to_map(p["at"])
		var from := to_map(p["from"])
		var pulse := fposmod(float(p["left"]), 1.0)
		draw_arc(at, 6.0 + 10.0 * pulse, 0.0, TAU, 24, Color(col, 1.0 - pulse), 2.0)
		if from.distance_to(at) > 4.0:
			var dir := (at - from).normalized()
			var tip := at - dir * 8.0
			draw_line(from, tip, Color(col, 0.85), 2.0)
			draw_line(tip, tip - dir.rotated(0.5) * 6.0, col, 2.0)
			draw_line(tip, tip - dir.rotated(-0.5) * 6.0, col, 2.0)
	_raid_pings = kept


func to_world(p: Vector2) -> Vector3:
	var t := p / size
	return Vector3(map_rect.position.x + t.x * map_rect.size.x, 0.0, map_rect.position.y + t.y * map_rect.size.y)


func to_map(p: Vector3) -> Vector2:
	return Vector2((p.x - map_rect.position.x) / map_rect.size.x, (p.z - map_rect.position.y) / map_rect.size.y) * size


## Expanding rings that draw the eye (a node depleted, an alert):
## [world position, colour, seconds left].
var _pings: Array = []
const PING_SECONDS := 2.5


func ping(at: Vector3, color: Color = Color("ffd34a")) -> void:
	_pings.append([at, color, PING_SECONDS])


func ping_count() -> int:
	return _pings.size()


func _tick_pings(delta: float) -> void:
	for p: Array in _pings:
		p[2] -= delta
	_pings = _pings.filter(func(p: Array) -> bool: return p[2] > 0.0)


func _draw_pings() -> void:
	for p: Array in _pings:
		var t: float = 1.0 - p[2] / PING_SECONDS
		var c: Color = p[1]
		for k in 2:
			var tt := fmod(t * 2.0 + k * 0.5, 1.0)
			draw_arc(to_map(p[0]), 4.0 + tt * 16.0, 0, TAU, 24, Color(c, 1.0 - tt), 2.0, true)


func _draw() -> void:
	if terrain != null:
		draw_texture_rect(terrain, Rect2(Vector2.ZERO, size), false)
	else:
		draw_rect(Rect2(Vector2.ZERO, size), Color("2a3217"))
		# Soft terrain mottling so the demo ground does not read as flat.
		for i in 6:
			var c := Vector2(fposmod(i * 71.3, size.x), fposmod(i * 43.7 + 30, size.y))
			draw_circle(c, size.x * 0.12, Color(0.22, 0.27, 0.12, 0.6))
	if world == null:
		return
	var fog_tex: Texture2D = fog.minimap_texture() if fog != null else null
	if fog_tex != null:
		var r: Rect2 = fog.grid_rect()
		var a := to_map(Vector3(r.position.x, 0, r.position.y))
		var b := to_map(Vector3(r.end.x, 0, r.end.y))
		draw_texture_rect(fog_tex, Rect2(a, b - a), false)
		_draw_ghosts()
	# Set lookup: a linear `selected.has` per unit made each redraw units x selection.
	_selected_set.clear()
	for id in selected:
		_selected_set[id] = true
	for e in world.entities():
		if e.hidden or (fog != null and not fog.shows(e)):
			continue
		var p := to_map(EntityViews.to_3d(e.position))
		match e.kind:
			Entity.Kind.RESOURCE:
				var col := Color("74d64e") if e.resource_kind == "food" else Color("5cb8ff")
				draw_rect(Rect2(p - Vector2(2.5, 2.5), Vector2(5, 5)), col)
			Entity.Kind.BUILDING:
				var s := maxf(6.0, Fixed.to_float(e.radius) / map_rect.size.x * size.x * 2.0)
				draw_rect(Rect2(p - Vector2(s, s) / 2.0, Vector2(s, s)), EntityViews.player_color(e.owner))
				draw_rect(Rect2(p - Vector2(s, s) / 2.0, Vector2(s, s)), Color(0, 0, 0, 0.6), false, 1.0)
				preload("building_roles.gd").draw_minimap(self, world.data, e, Rect2(p - Vector2(s, s) / 2.0,
					Vector2(s, s)), e.owner == local_player)
			Entity.Kind.UNIT:
				if _selected_set.has(e.id):
					draw_circle(p, 3.2, Color.WHITE)
				draw_circle(p, 2.2, EntityViews.player_color(e.owner).lightened(0.15))
	_draw_raid_pings()
	_draw_view_frustum()
	_draw_pings()
	draw_rect(Rect2(Vector2.ZERO, size), Color("8a5d22"), false, 2.0)


## Enemy buildings last seen in fog: dim outlined squares.
func _draw_ghosts() -> void:
	var ghosts: Dictionary = fog.ghosts()
	for id: int in ghosts:
		var g: Dictionary = ghosts[id]
		var p := to_map(EntityViews.to_3d(g["position"]))
		var col: Color = EntityViews.player_color(int(g["owner"]))
		draw_rect(Rect2(p - Vector2(3, 3), Vector2(6, 6)), Color(col, 0.45))
		draw_rect(Rect2(p - Vector2(3, 3), Vector2(6, 6)), Color(0, 0, 0, 0.6), false, 1.0)


## The camera's ground footprint (a trapezoid for an angled camera).
func _draw_view_frustum() -> void:
	if camera_rig == null:
		return
	var vp := camera_rig.get_viewport().get_visible_rect().size
	var corners := [Vector2(0, 0), Vector2(vp.x, 0), Vector2(vp.x, vp.y), Vector2(0, vp.y)]
	var pts := PackedVector2Array()
	for c: Vector2 in corners:
		var g: Variant = camera_rig.screen_to_ground(c)
		if g == null:
			return
		pts.append(to_map(g))
	pts.append(pts[0])
	draw_polyline(pts, Color(1, 1, 1, 0.85), 1.5, true)
