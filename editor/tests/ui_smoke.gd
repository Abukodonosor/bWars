## UI smoke test: drives the real editor window with synthetic mouse and key
## events (the same path a user's input takes), then checks the documents.
##   godot --headless --path client res://editor/tests/ui_smoke.tscn
## Exits 0 when every check passes. Never saves anything.
extends Node

var editor
var _fails := 0


func _ready() -> void:
	get_window().size = Vector2i(1600, 900)
	editor = preload("res://editor/editor_main.tscn").instantiate()
	add_child(editor)
	get_tree().create_timer(90.0).timeout.connect(func() -> void:
		print("TIMEOUT")
		get_tree().quit(1))
	_run.call_deferred()


func check(cond: bool, what: String) -> void:
	print("  %s  %s" % ["ok  " if cond else "FAIL", what])
	if not cond:
		_fails += 1


func _frames(n: int = 2) -> void:
	for i in n:
		await get_tree().process_frame


func _key(code: Key, ctrl: bool = false, shift: bool = false) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.ctrl_pressed = ctrl
	e.shift_pressed = shift
	e.pressed = true
	Input.parse_input_event(e)
	await _frames()
	var up := e.duplicate()
	up.pressed = false
	Input.parse_input_event(up)
	await _frames()


func _mouse(pos: Vector2, button: MouseButton, pressed: bool, shift: bool = false) -> void:
	var e := InputEventMouseButton.new()
	e.position = pos
	e.global_position = pos
	e.button_index = button
	e.pressed = pressed
	e.shift_pressed = shift
	Input.parse_input_event(e)
	await _frames()


func _move(pos: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	Input.parse_input_event(e)
	Input.warp_mouse(pos)
	await _frames()


func _click(pos: Vector2, shift: bool = false) -> void:
	await _move(pos)
	await _mouse(pos, MOUSE_BUTTON_LEFT, true, shift)
	await _mouse(pos, MOUSE_BUTTON_LEFT, false, shift)


func _run() -> void:
	await _frames(10)
	var me = editor.map_editor
	var doc = me.doc
	var view = me.view
	var center: Vector2 = view.get_global_rect().get_center()
	view.rig.focus(Vector3(40, 0, 90))
	view.rig.set_distance(40)
	await _frames(3)

	print("map: terrain brush")
	var steps_before: int = doc.history.labels().size()
	var heights_before: PackedInt32Array = doc.map.heights.duplicate()
	await _key(KEY_1)
	check(view.tool == view.Tool.TERRAIN and view.brush == doc.Brush.RAISE, "key 1 picks the raise brush")
	await _move(center)
	await _mouse(center, MOUSE_BUTTON_LEFT, true)
	for i in 6:
		await _move(center + Vector2(i * 8, 0))
	await _mouse(center + Vector2(40, 0), MOUSE_BUTTON_LEFT, false)
	check(doc.map.heights != heights_before, "dragging the brush raises terrain")
	check(doc.history.labels().size() == steps_before + 1, "a whole stroke is one undo step")
	await _key(KEY_Z, true)
	check(doc.map.heights == heights_before, "Ctrl+Z undoes the stroke")
	await _key(KEY_Y, true)
	check(doc.map.heights != heights_before, "Ctrl+Y redoes it")
	await _key(KEY_Z, true)

	print("map: place a tunnel pair")
	var buildings_before: int = doc.map.buildings.size()
	await _key(KEY_T)
	check(me._category == "tunnels", "T opens the tunnel palette")
	me._palette.select(0)
	me._on_palette_pick(0)
	await _frames()
	# Dry ground on the player-1 side of the creek (water now fails validation).
	await _click(_screen_of(view, Vector2(24, 76)))
	await _click(_screen_of(view, Vector2(44, 70)))
	check(doc.map.buildings.size() == buildings_before + 2, "two clicks place both entrances")
	var a: Dictionary = doc.map.buildings[-2]
	var b: Dictionary = doc.map.buildings[-1]
	check(a.get("linked_to") == b["id"] and b.get("linked_to") == a["id"], "the entrances are linked")
	check(doc.problems(me.data_ids()).is_empty(), "the map stays valid: %s" % [doc.problems(me.data_ids())])
	check(view.tool == view.Tool.SELECT, "placing ends in the select tool")

	print("map: box select, delete, undo")
	var objects_before := _count_objects(doc)
	await _key(KEY_Q)
	# Box around objects we can see, built from their screen positions so the
	# test holds whatever framing the game camera uses.
	var box := Rect2()
	var picked := 0
	var view_rect: Rect2 = view.get_global_rect().grow(-40)
	for o: Dictionary in doc.map.doodads + doc.map.resources:
		var sp := _screen_of(view, Vector2(o["x"], o["y"]))
		if view_rect.has_point(sp) and not view.rig.camera.is_position_behind(Vector3(o["x"], 0, o["y"])):
			box = Rect2(sp, Vector2.ZERO) if picked == 0 else box.expand(sp)
			picked += 1
			if picked >= 3:
				break
	check(picked > 0, "objects visible to box-select (%d)" % picked)
	box = box.grow(12).intersection(view_rect)
	var from := box.position
	var to := box.end
	await _move(from)
	await _mouse(from, MOUSE_BUTTON_LEFT, true)
	await _move((from + to) / 2.0)
	await _move(to)
	await _mouse(to, MOUSE_BUTTON_LEFT, false)
	var selected: int = doc.selection.size()
	check(selected > 0, "drag box selects objects (%d)" % selected)
	await _key(KEY_DELETE)
	check(_count_objects(doc) < objects_before, "Del deletes the selection")
	await _key(KEY_Z, true)
	check(_count_objects(doc) == objects_before, "Ctrl+Z brings them back")
	await _key(KEY_Z, true)
	check(doc.map.buildings.size() == buildings_before, "undo removes the tunnel pair")
	print("map: camp preset, duplicate, inspector")
	var camps_before: int = doc.map.creep_camps.size()
	var units_before: int = doc.map.units.size()
	await _key(KEY_C)
	me._on_palette_pick(0)
	await _click(center + Vector2(60, 80))
	check(doc.map.creep_camps.size() == camps_before + 1, "clicking places a creep camp")
	check(doc.map.units.size() > units_before, "with its creeps")
	await _key(KEY_Z, true)
	check(doc.map.creep_camps.size() == camps_before and doc.map.units.size() == units_before, "one undo removes camp and creeps")
	var doodad_id: int = doc.map.doodads[0]["id"]
	doc.set_selection([doodad_id])
	await _frames()
	var doodads_before: int = doc.map.doodads.size()
	await _key(KEY_D, true)
	check(doc.map.doodads.size() == doodads_before + 1, "Ctrl+D duplicates the selection")
	var spin: SpinBox = null
	for c in _all(me._inspector):
		if c is SpinBox:
			spin = c
			break
	check(spin != null, "the inspector shows number fields")
	if spin != null:
		var undo_steps: int = doc.history.labels().size()
		spin.value = spin.value + 1.0
		spin.value = spin.value + 1.0
		await _frames()
		check(doc.history.labels().size() == undo_steps + 1, "two nudges of one field are one undo step")
		await _key(KEY_Z, true)
	await _key(KEY_Z, true)
	check(doc.map.doodads.size() == doodads_before, "undo the duplicate")
	check(not doc.history.can_undo(), "back at the opened map")
	check(not me.is_dirty(), "and the map is clean again")

	print("data: edit a field through the form")
	await _key(KEY_2, true)
	check(editor.module == editor.Module.DATA, "Ctrl+2 opens the data editor")
	var de = editor.data_editor
	de.select_record("unit", "ant_soldier")
	await _frames(3)
	var hp_spin: SpinBox = _find_field(de._form, "$.hp")
	check(hp_spin != null, "the HP field exists")
	if hp_spin != null:
		hp_spin.value = 444
		await _frames(3)
		check(int(editor.repo.get_data("unit", "ant_soldier")["hp"]) == 444, "editing HP updates the record")
		check(editor.repo.is_dirty(), "data is marked unsaved")
		await _key(KEY_Z, true)
		check(int(editor.repo.get_data("unit", "ant_soldier")["hp"]) == 360, "Ctrl+Z restores HP")
	var bad_spin: SpinBox = _find_field(de._form, "$.attack.cooldown")
	if bad_spin != null:
		# A bad value must show inline and in the banner, not crash or save.
		var d: Dictionary = editor.repo.get_data("unit", "ant_soldier").duplicate(true)
		d["attack"]["cooldown"] = 0
		de._on_form_edited(d, "test", "")
		await _frames(3)
		check(de._banner_label.text.contains("problem"), "invalid value shows in the banner")
		await _key(KEY_Z, true)
	check(not editor.repo.is_dirty() or editor.data_history.can_redo(), "data back to the saved state")

	print("tech tree")
	await _key(KEY_3, true)
	await _frames(5)
	var nodes := 0
	for c in editor.tech_graph._graph.get_children():
		if c is GraphNode:
			nodes += 1
	check(nodes >= 10, "the ants tech tree shows unit and mutation nodes (%d)" % nodes)

	print("\n%s" % ("UI smoke passed" if _fails == 0 else "%d UI check(s) failed" % _fails))
	get_tree().quit(0 if _fails == 0 else 1)


## Window position of a ground point in the map view.
func _screen_of(view, p: Vector2) -> Vector2:
	var cam: Camera3D = view.rig.camera
	var vp: Vector2 = cam.unproject_position(Vector3(p.x, view.doc.map.height_at(p), p.y))
	return view.get_global_rect().position + vp * view.size / Vector2(view._viewport.size)


func _all(n: Node) -> Array:
	var out: Array = []
	for c in n.get_children():
		out.append(c)
		out.append_array(_all(c))
	return out


func _count_objects(doc) -> int:
	var n: int = doc.map.start_locations.size()
	for l in ["resources", "buildings", "units", "creep_camps", "doodads", "regions"]:
		n += (doc.map.get(l) as Array).size()
	return n


func _find_field(n: Node, path: String) -> Node:
	if n.has_meta("field_path") and n.get_meta("field_path") == path:
		return n
	for c in n.get_children():
		var f := _find_field(c, path)
		if f != null:
			return f
	return null
