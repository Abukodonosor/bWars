## The map editor's 3D viewport: terrain, objects, brush cursor, picking and
## the mouse side of every tool. Tool choice and settings come from the map
## editor panel; all changes go through the MapDocument so they are undoable.
extends "map_view_scene.gd"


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
