## Scene setup, document hookup, tool switching and placement of map_view.gd
## (split out to keep files short). map_view.gd extends this.
extends "map_view_base.gd"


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
