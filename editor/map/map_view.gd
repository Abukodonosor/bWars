## The map editor's 3D viewport: terrain, objects, brush cursor, picking and
## the mouse side of every tool. Tool choice and settings come from the map
## editor panel; all changes go through the MapDocument so they are undoable.
extends Control

signal hover_changed(world: Vector2, valid: bool)
signal status(text: String)
## Emitted after the viewport finished a tool gesture that the panel cares about.
signal tool_finished(tool: String)

const MapData = preload("res://sim/map_data.gd")
const CollisionDef = preload("res://sim/collision_def.gd")
const MapDocument = preload("map_document.gd")
const TerrainRenderer = preload("terrain_renderer.gd")
const Visuals = preload("object_visuals.gd")
const EditorCamera = preload("editor_camera.gd")
const ETheme = preload("res://editor/ui/editor_theme.gd")

enum Tool { SELECT, TERRAIN, PLACE }

## Brush dabs per second while the mouse is held.
const DAB_RATE := 24.0
const PICK_SLACK_PX := 12.0

var doc: MapDocument
## DataRepo, for unit/building radii and tags. May be null in tests.
var repo
var tool: Tool = Tool.SELECT
var brush: MapDocument.Brush = MapDocument.Brush.RAISE
var brush_radius := 6.0
var brush_strength := 0.5
var paint_index := 0
## What PLACE puts down: {"list": "units", "fields": {...}, "label": "Spider Widow"}.
var place_spec: Dictionary = {}
var show_grid := false:
	set(v):
		show_grid = v
		if terrain:
			terrain.show_grid = v
var show_pathing := false
var show_regions := false:
	set(v):
		if v != show_regions:
			show_regions = v
			if doc != null:
				_rebuild_objects()

var terrain: TerrainRenderer
var rig: EditorCamera
var _viewport: SubViewport
var _container: SubViewportContainer
var _objects_root: Node3D
var _links: MeshInstance3D
var _ghost: Node3D
var _box: Panel
var _hint: Label

var _hover_world := Vector2(-1, -1)
var _hover_valid := false
var _painting := false
var _dab_accum := 0.0
var _press_pos := Vector2.ZERO
var _press_world := Vector2.ZERO
var _box_selecting := false
var _dragging := false
var _drag_started := false
var _drag_offsets: Dictionary = {}
var _panning := false
var _pan_last := Vector2.ZERO
var _pending_tunnel := -1
## sel id -> Node3D
var _visuals: Dictionary = {}


func _ready() -> void:
	clip_contents = true
	focus_mode = Control.FOCUS_CLICK
	_container = SubViewportContainer.new()
	_container.stretch = true
	_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_container)
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.handle_input_locally = false
	_viewport.audio_listener_enable_3d = false
	_container.add_child(_viewport)
	_build_scene()
	_box = Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.45, 1.0, 0.55, 0.12)
	sb.border_color = Color(0.5, 1.0, 0.6, 0.9)
	sb.set_border_width_all(1)
	_box.add_theme_stylebox_override("panel", sb)
	_box.visible = false
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)
	_hint = Label.new()
	_hint.position = Vector2(10, 10)
	_hint.add_theme_stylebox_override("normal", ETheme.box(Color(0.07, 0.075, 0.085, 0.78), 4, Color.TRANSPARENT, 0, 10, 4))
	_hint.add_theme_color_override("font_color", Color(0.9, 0.91, 0.93))
	_hint.add_theme_font_size_override("font_size", 12)
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hint)


func _build_scene() -> void:
	var root := Node3D.new()
	_viewport.add_child(root)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.3, 0.45, 0.65)
	sky_mat.sky_horizon_color = Color(0.62, 0.68, 0.72)
	sky_mat.ground_bottom_color = Color(0.12, 0.11, 0.1)
	sky_mat.ground_horizon_color = Color(0.5, 0.52, 0.5)
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	env.ssao_intensity = 1.4
	env.glow_enabled = true
	env.glow_intensity = 0.4
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, 38, 0)
	sun.light_energy = 1.35
	sun.light_color = Color(1.0, 0.96, 0.88)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 220.0
	root.add_child(sun)
	terrain = TerrainRenderer.new()
	root.add_child(terrain)
	_objects_root = Node3D.new()
	root.add_child(_objects_root)
	_links = MeshInstance3D.new()
	_links.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(_links)
	rig = EditorCamera.new()
	var cam := Camera3D.new()
	cam.name = "Camera3D"
	cam.current = true
	cam.far = 1000.0
	rig.add_child(cam)
	rig.ground_ray = func(o: Vector3, d: Vector3) -> Variant: return terrain.raycast(o, d)
	root.add_child(rig)


func set_document(d: MapDocument) -> void:
	doc = d
	doc.map_replaced.connect(_on_map_replaced)
	doc.map_changed.connect(_on_map_changed)
	doc.selection_changed.connect(_rebuild_objects)
	_on_map_replaced()


func _on_map_replaced() -> void:
	terrain.set_map(doc.map)
	terrain.show_grid = show_grid
	var size := doc.map.world_size()
	rig.bounds = Rect2(Vector2.ZERO, size)
	frame_all()
	_pending_tunnel = -1
	_rebuild_objects()


func frame_all() -> void:
	var size := doc.map.world_size()
	rig.focus(Vector3(size.x / 2.0, 0, size.y / 2.0 + size.y * 0.08))
	rig.set_distance(clampf(maxf(size.x, size.y) * 0.95, 20.0, rig.max_distance))


func focus_on(p: Vector2) -> void:
	rig.focus(Vector3(p.x, 0, p.y))


func camera_ground_rect() -> Rect2:
	# Ground footprint of the view, for the minimap frame.
	var vs := _viewport.size
	var pts: Array[Vector2] = []
	for c: Vector2 in [Vector2(0, 0), Vector2(vs.x, 0), Vector2(vs.x, vs.y), Vector2(0, vs.y)]:
		var o := rig.camera.project_ray_origin(c)
		var n := rig.camera.project_ray_normal(c)
		var hit: Variant = Plane(Vector3.UP, 0.0).intersects_ray(o, n)
		if hit != null:
			pts.append(Vector2(hit.x, hit.z))
	if pts.is_empty():
		return Rect2()
	var r := Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		r = r.expand(p)
	return r


func _on_map_changed(what: String, rect: Rect2i) -> void:
	match what:
		"terrain", "heights":
			if rect.size == Vector2i.ZERO:
				terrain.rebuild_all()
			else:
				terrain.rebuild_rect(rect)
			if what == "heights":
				_rebuild_objects()
		"meta":
			terrain.rebuild_all()
		"objects":
			_rebuild_objects()


# --- Object visuals ---

func _unit_info(unit_id: String) -> Dictionary:
	return repo.get_data("unit", unit_id) if repo != null else {}


func _building_info(building_id: String) -> Dictionary:
	return repo.get_data("building", building_id) if repo != null else {}


func _ground_y(o: Dictionary) -> float:
	return doc.map.height_at(Vector2(o["x"], o["y"]))


func _rebuild_objects() -> void:
	for c in _objects_root.get_children():
		c.queue_free()
	_visuals.clear()
	var m := doc.map
	for s in m.start_locations:
		_add_visual(-(int(s["player"]) + 1), s, Visuals.make_start(int(s["player"])), 3.0)
	for r in m.resources:
		_add_visual(r["id"], r, Visuals.make_resource(str(r["resource"]), int(r["amount"])), 1.2)
	for b in m.buildings:
		var info := _building_info(str(b["building"]))
		var radius := CollisionDef.footprint_radius(info)
		var v := Visuals.make_building(radius, ETheme.player_color(int(b.get("owner", -1))), info.get("tags", []))
		_add_visual(b["id"], b, v, radius)
	for u in m.units:
		var info := _unit_info(str(u["unit"]))
		var radius := CollisionDef.unit_radius(info)
		var v := Visuals.make_unit(radius * 1.6, ETheme.player_color(int(u.get("owner", -1))),
			info.get("movement", "ground") == "air", (info.get("tags", []) as Array).has("worker"))
		_add_visual(u["id"], u, v, radius * 1.6)
	for c in m.creep_camps:
		_add_visual(c["id"], c, Visuals.make_camp(float(c.get("guard_radius", 6.0)), int(c.get("level", 1))), 0.8)
	for s in m.expansion_sites:
		_add_visual(s["id"], s, Visuals.ring(float(s.get("radius", 6.0)), 0.35, Color("#ffd34a") if s.has("player") else Color("#f2e6b8")), 0.8)
	for d in m.doodads:
		_add_visual(d["id"], d, Visuals.make_doodad(str(d["doodad"]), float(d.get("scale", 1.0))), 0.8 * float(d.get("scale", 1.0)))
	for r in m.regions:
		# Regions only matter while working on them; elsewhere they are clutter.
		if show_regions or doc.selection.has(int(r["id"])):
			_add_visual(r["id"], r, Visuals.make_region(float(r["w"]), float(r["h"])), 0.0, false)
	_rebuild_links()


func _add_visual(sel_id: int, o: Dictionary, node: Node3D, radius: float, centered: bool = true) -> void:
	node.position = Vector3(o["x"], _ground_y(o) if centered else doc.map.height_at(Vector2(o["x"], o["y"])) - 0.5, o["y"])
	if o.has("facing"):
		node.rotation.y = -deg_to_rad(float(o["facing"]))
	if doc.selection.has(sel_id):
		if centered:
			node.add_child(Visuals.make_selection(radius))
		else:
			node.add_child(Visuals.make_selection(0.6))
	_objects_root.add_child(node)
	_visuals[sel_id] = node


## Arcs between linked tunnel entrances and from creeps to their camp.
func _rebuild_links() -> void:
	var im := ImmediateMesh.new()
	var any := false
	var m := doc.map
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	for b in m.buildings:
		if b.has("linked_to") and int(b["id"]) < int(b["linked_to"]):
			var o := m.find_object(int(b["linked_to"]))
			if o.is_empty():
				continue
			any = true
			var a3 := Vector3(b["x"], _ground_y(b) + 0.5, b["y"])
			var b3 := Vector3(o["x"], _ground_y(o) + 0.5, o["y"])
			var lift := a3.distance_to(b3) * 0.18
			var prev := a3
			for i in range(1, 33):
				var t := i / 32.0
				var p := a3.lerp(b3, t) + Vector3(0, sin(t * PI) * lift, 0)
				im.surface_set_color(Color(0.95, 0.7, 0.35, 0.9))
				im.surface_add_vertex(prev)
				im.surface_set_color(Color(0.95, 0.7, 0.35, 0.9))
				im.surface_add_vertex(p)
				prev = p
	if not any:
		im.surface_set_color(Color.TRANSPARENT)
		im.surface_add_vertex(Vector3.ZERO)
		im.surface_add_vertex(Vector3.ZERO)
	im.surface_end()
	_links.mesh = im
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.vertex_color_use_as_albedo = true
	lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_links.material_override = lm


# --- Input ---

func _process(delta: float) -> void:
	if doc == null or not is_visible_in_tree():
		return
	_update_hover()
	if _painting and tool == Tool.TERRAIN and _hover_valid:
		_dab_accum += delta * DAB_RATE
		while _dab_accum >= 1.0:
			_dab_accum -= 1.0
			doc.apply_brush(brush, _hover_world, brush_radius, brush_strength, paint_index)
	_update_cursor()
	_update_hint()


func _update_hover() -> void:
	var mp := get_local_mouse_position()
	if not Rect2(Vector2.ZERO, size).has_point(mp):
		return
	var hit: Variant = rig.screen_to_ground(_to_viewport(mp))
	var valid: bool = hit != null and doc.map.contains(Vector2(hit.x, hit.z))
	var w := Vector2(hit.x, hit.z) if hit != null else Vector2(-1, -1)
	if w != _hover_world or valid != _hover_valid:
		_hover_world = w
		_hover_valid = valid
		hover_changed.emit(w, valid)


func _update_cursor() -> void:
	var inside := Rect2(Vector2.ZERO, size).has_point(get_local_mouse_position())
	if tool == Tool.TERRAIN and _hover_valid and inside:
		var col := Color(1.0, 0.78, 0.32)
		match brush:
			MapDocument.Brush.LOWER: col = Color(0.45, 0.75, 1.0)
			MapDocument.Brush.PAINT:
				col = Color(str(doc.map.terrain_types[paint_index].get("color", "#ffffff"))).lightened(0.35)
			MapDocument.Brush.SMOOTH, MapDocument.Brush.FLATTEN: col = Color(0.75, 1.0, 0.6)
		terrain.set_brush(Vector3(_hover_world.x, 0, _hover_world.y), brush_radius, col)
	else:
		terrain.hide_brush()
	if _ghost != null:
		_ghost.visible = tool == Tool.PLACE and _hover_valid and inside
		if _ghost.visible:
			_ghost.position = Vector3(_hover_world.x, doc.map.height_at(_hover_world), _hover_world.y)


func _update_hint() -> void:
	var t := ""
	match tool:
		Tool.SELECT:
			t = "Select  ·  click / drag box · Shift adds · drag to move · Del deletes"
		Tool.TERRAIN:
			t = "%s brush  ·  radius %s  ·  strength %d%%  ·  [ ] resize · Shift+wheel strength" % [
				MapDocument.Brush.keys()[brush].capitalize(), String.num(brush_radius, 1), roundi(brush_strength * 100)]
		Tool.PLACE:
			t = "Place %s  ·  click to place · Shift keeps placing · right-click / Esc cancels" % place_spec.get("label", "")
			if _pending_tunnel >= 0:
				t = "Tunnel  ·  click where the other end of the tunnel goes"
	_hint.text = t


## Control-local mouse position -> subviewport pixel position.
func _to_viewport(p: Vector2) -> Vector2:
	if size.x <= 0 or size.y <= 0:
		return p
	return p * Vector2(_viewport.size) / size


func _gui_input(event: InputEvent) -> void:
	if doc == null:
		return
	if event is InputEventMouseButton:
		_mouse_button(event)
		accept_event()
	elif event is InputEventMouseMotion:
		_mouse_motion(event)
	elif event is InputEventPanGesture:
		rig.zoom_by(event.delta.y)


func _mouse_button(e: InputEventMouseButton) -> void:
	var vp := _to_viewport(e.position)
	if e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and e.pressed:
		var dir := -1.0 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0
		if e.shift_pressed and tool == Tool.TERRAIN:
			brush_strength = clampf(brush_strength - dir * 0.05, 0.05, 1.0)
			status.emit("Brush strength %d%%" % roundi(brush_strength * 100))
		elif e.ctrl_pressed and tool == Tool.TERRAIN:
			brush_radius = clampf(brush_radius - dir * 0.5, 0.5, 30.0)
			status.emit("Brush radius %s" % String.num(brush_radius, 1))
		else:
			rig.zoom_by(dir)
		return
	if e.button_index == MOUSE_BUTTON_MIDDLE:
		_panning = e.pressed
		_pan_last = vp
		return
	if e.button_index == MOUSE_BUTTON_RIGHT and e.pressed:
		if tool == Tool.PLACE:
			cancel_tool()
		elif _dragging:
			doc.cancel_edit()
			_dragging = false
		return
	if e.button_index != MOUSE_BUTTON_LEFT:
		return
	grab_focus()
	if e.pressed:
		_press_pos = e.position
		_press_world = _hover_world
		match tool:
			Tool.TERRAIN:
				if _hover_valid:
					doc.begin_edit("%s terrain" % MapDocument.Brush.keys()[brush].capitalize())
					if brush == MapDocument.Brush.FLATTEN:
						doc.set_flatten_from(_hover_world)
					doc.apply_brush(brush, _hover_world, brush_radius, brush_strength, paint_index)
					_painting = true
					_dab_accum = 0.0
			Tool.PLACE:
				if _hover_valid:
					_place_at(_hover_world, e.shift_pressed)
			Tool.SELECT:
				var hit := pick(vp)
				if hit == 0:
					_box_selecting = true
					if not e.shift_pressed:
						doc.set_selection([])
				else:
					if e.shift_pressed:
						var sel := doc.selection.duplicate()
						if sel.has(hit):
							sel.erase(hit)
						else:
							sel.append(hit)
						doc.set_selection(sel)
					elif not doc.selection.has(hit):
						doc.set_selection([hit])
					_dragging = doc.selection.has(hit)
					_drag_started = false
					_drag_offsets.clear()
					for sid in doc.selection:
						var o := doc.object(sid)
						if not o.is_empty():
							_drag_offsets[sid] = Vector2(o["x"], o["y"]) - _hover_world
	else:
		if _painting:
			_painting = false
			doc.commit_edit()
			tool_finished.emit("terrain")
		if _box_selecting:
			_box_selecting = false
			_box.visible = false
			if _press_pos.distance_to(e.position) > 4.0:
				_finish_box(Rect2(_press_pos, e.position - _press_pos).abs(), e.shift_pressed)
		if _dragging:
			_dragging = false
			if _drag_started:
				doc.commit_edit()
				status.emit("Moved %d object(s)" % _drag_offsets.size())


func _mouse_motion(e: InputEventMouseMotion) -> void:
	var vp := _to_viewport(e.position)
	if _panning:
		rig.drag_pan(_pan_last, vp)
		_pan_last = vp
		return
	if _box_selecting:
		var r := Rect2(_press_pos, e.position - _press_pos).abs()
		_box.visible = r.size.length() > 4.0
		_box.position = r.position
		_box.size = r.size
	elif _dragging and _hover_valid:
		if not _drag_started:
			if _press_pos.distance_to(e.position) < 4.0:
				return
			_drag_started = true
			doc.begin_edit("Move %d object(s)" % _drag_offsets.size())
		for sid: int in _drag_offsets:
			doc.move_object(sid, _hover_world + _drag_offsets[sid])


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if _dragging:
			doc.cancel_edit()
			_dragging = false
		elif _painting:
			_painting = false
			doc.cancel_edit()
		elif tool == Tool.PLACE:
			cancel_tool()


func cancel_tool() -> void:
	_pending_tunnel = -1
	set_tool(Tool.SELECT)
	tool_finished.emit("place_cancelled")


func set_tool(t: Tool) -> void:
	tool = t
	if t != Tool.PLACE:
		_pending_tunnel = -1
	_rebuild_ghost()


func set_place_spec(spec: Dictionary) -> void:
	place_spec = spec
	_pending_tunnel = -1
	set_tool(Tool.PLACE)


func _rebuild_ghost() -> void:
	if _ghost != null:
		_ghost.queue_free()
		_ghost = null
	if tool != Tool.PLACE or place_spec.is_empty():
		return
	var f: Dictionary = place_spec.get("fields", {})
	match str(place_spec.get("list", "")):
		"units":
			var info := _unit_info(str(f.get("unit", "")))
			_ghost = Visuals.make_unit(CollisionDef.unit_radius(info) * 1.6, ETheme.player_color(int(f.get("owner", -1))),
				info.get("movement", "ground") == "air")
		"buildings":
			var info := _building_info(str(f.get("building", "")))
			_ghost = Visuals.make_building(CollisionDef.footprint_radius(info), ETheme.player_color(int(f.get("owner", -1))), info.get("tags", []))
		"resources":
			_ghost = Visuals.make_resource(str(f.get("resource", "food")), int(f.get("amount", 1500)))
		"doodads":
			_ghost = Visuals.make_doodad(str(f.get("doodad", "pebble")), float(f.get("scale", 1.0)))
		"creep_camps":
			_ghost = Visuals.make_camp(float(f.get("guard_radius", 6.0)), int(f.get("level", 1)))
		"start_locations":
			_ghost = Visuals.make_start(int(f.get("player", 0)))
		"regions":
			_ghost = Visuals.make_region(float(f.get("w", 8.0)), float(f.get("h", 8.0)))
	if _ghost != null:
		_ghost.visible = false
		_objects_root.get_parent().add_child(_ghost)
		_ghost.propagate_call("set", ["transparency", 0.45])


func _place_at(p: Vector2, keep: bool) -> void:
	var list := str(place_spec.get("list", ""))
	var fields: Dictionary = place_spec.get("fields", {}).duplicate(true)
	var label := str(place_spec.get("label", list))
	var x := MapDocument._round_pos(p.x)
	var y := MapDocument._round_pos(p.y)
	fields["x"] = x
	fields["y"] = y
	var placed := 0
	match list:
		"start_locations":
			doc.edit("Place start location %d" % (int(fields["player"]) + 1),
				func() -> void: doc.set_start_location(int(fields["player"]), p))
			placed = -(int(fields["player"]) + 1)
		"creep_camp_preset":
			# A camp plus its creeps in a small circle, like WC3's camp tool.
			doc.begin_edit("Place creep camp")
			var members: Array = fields.get("units", [])
			var camp_fields := {"name": fields.get("name", "Creep camp"), "x": x, "y": y,
				"guard_radius": fields.get("guard_radius", 6.0), "level": fields.get("level", 1)}
			# Neutral presets carry difficulty, recommended hero level and leash/respawn.
			for k in ["difficulty", "hero_level", "preset", "leash_radius", "respawn"]:
				if fields.has(k):
					camp_fields[k] = fields[k]
			placed = doc.add_object("creep_camps", camp_fields)
			# Nests, mounds and caches sit in the middle; the creeps ring around them.
			var structures: Array = fields.get("structures", [])
			for sid: Variant in structures:
				doc.add_object("buildings", {"building": sid, "owner": -1, "x": x, "y": y, "camp": placed})
			for i in members.size():
				var a := TAU * i / maxf(members.size(), 1)
				var off := Vector2(cos(a), sin(a)) * (3.6 if not structures.is_empty() else 1.6 if members.size() > 1 else 0.0)
				doc.add_object("units", {"unit": members[i], "owner": -1,
					"x": MapDocument._round_pos(clampf(x + off.x, 0, doc.map.world_size().x)),
					"y": MapDocument._round_pos(clampf(y + off.y, 0, doc.map.world_size().y)),
					"facing": float(roundi(rad_to_deg(a + PI)) % 360), "camp": placed})
			doc.commit_edit()
		"tunnel":
			if _pending_tunnel < 0:
				doc.begin_edit("Place tunnel")
				_pending_tunnel = doc.add_object("buildings", {"building": fields["building"], "owner": -1, "x": x, "y": y})
				status.emit("First entrance placed. Click where the other end goes.")
				return
			var other := doc.add_object("buildings", {"building": fields["building"], "owner": -1, "x": x, "y": y})
			doc.link_tunnel(_pending_tunnel, other)
			doc.commit_edit()
			placed = other
			_pending_tunnel = -1
		_:
			fields.erase("x")
			fields.erase("y")
			var ordered := {}
			for k in ["resource", "building", "unit", "doodad", "name", "owner"]:
				if fields.has(k):
					ordered[k] = fields[k]
			if list == "resources":
				ordered["amount"] = fields.get("amount", 1500)
			ordered["x"] = x
			ordered["y"] = y
			for k: String in fields:
				if not ordered.has(k):
					ordered[k] = fields[k]
			doc.begin_edit("Place %s" % label)
			placed = doc.add_object(list, ordered)
			doc.commit_edit()
	doc.set_selection([placed])
	status.emit("Placed %s" % label)
	if not keep:
		cancel_tool()


## Selection id under a viewport pixel, or 0.
func pick(vp_pos: Vector2) -> int:
	var cam := rig.camera
	var best := 0
	var best_d := INF
	for sid: int in _visuals:
		var o := doc.object(sid)
		if o.is_empty():
			continue
		var list := doc.kind_of(sid)
		var world := Vector3(o["x"], _ground_y(o) + 0.5, o["y"])
		if list == "regions":
			var r := Rect2(o["x"], o["y"], o["w"], o["h"])
			var g: Variant = rig.screen_to_ground(vp_pos)
			if g != null and r.has_point(Vector2(g.x, g.z)):
				# Regions lose to anything else under the cursor.
				if best == 0:
					best = sid
					best_d = PICK_SLACK_PX
			continue
		if cam.is_position_behind(world):
			continue
		var radius_px := _radius_px(sid, world)
		var d := cam.unproject_position(world).distance_to(vp_pos)
		if list == "creep_camps":
			# Pick a camp by its centre marker, not its whole guard ring.
			radius_px = 10.0
		if d <= radius_px + PICK_SLACK_PX and d < best_d:
			best = sid
			best_d = d
	return best


func _radius_px(sid: int, world: Vector3) -> float:
	var o := doc.object(sid)
	var r := 0.8
	match doc.kind_of(sid):
		"buildings": r = CollisionDef.footprint_radius(_building_info(str(o.get("building", ""))))
		"units": r = CollisionDef.unit_radius(_unit_info(str(o.get("unit", "")))) * 1.6
		"start_locations": r = 1.5
		"resources": r = 1.2
	var cam := rig.camera
	var a := cam.unproject_position(world)
	var b := cam.unproject_position(world + cam.global_transform.basis.x * r)
	return a.distance_to(b)


func _finish_box(screen_rect: Rect2, additive: bool) -> void:
	var r := Rect2(_to_viewport(screen_rect.position), _to_viewport(screen_rect.end) - _to_viewport(screen_rect.position))
	var sel: Array[int] = []
	if additive:
		sel.assign(doc.selection)
	for sid: int in _visuals:
		if doc.kind_of(sid) == "regions":
			continue
		var o := doc.object(sid)
		var world := Vector3(o["x"], _ground_y(o), o["y"])
		if not rig.camera.is_position_behind(world) and r.has_point(rig.camera.unproject_position(world)):
			if not sel.has(sid):
				sel.append(sid)
	doc.set_selection(sel)
	status.emit("%d object(s) selected" % sel.size())


func hover_world() -> Vector2:
	return _hover_world if _hover_valid else Vector2(-1, -1)
