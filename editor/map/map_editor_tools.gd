## Tool switching, history/problems/meta panels and the shell's commands of
## map_editor.gd (split out to keep files short). map_editor_inspector.gd
## extends this.
extends "map_editor_base.gd"


# --- Tools ---

func _select_brush(b: MapDocument.Brush) -> void:
	view.brush = b
	view.set_tool(MapView.Tool.TERRAIN)
	if _brush_buttons.has(b):
		_brush_buttons[b].button_pressed = true
	if _tabs.current_tab != 0:
		_tabs.current_tab = 0


func _set_select_tool() -> void:
	view.set_tool(MapView.Tool.SELECT)
	_palette.deselect_all()


func _on_tool_finished(what: String) -> void:
	if what == "place_cancelled":
		_palette.deselect_all()


func _set_category(cat: String, show_tab: bool = true) -> void:
	_category = cat
	_category_buttons[cat].button_pressed = true
	view.show_regions = cat == "regions"
	if show_tab and _tabs.current_tab != 1:
		_tabs.current_tab = 1
	var owned := cat in ["units", "buildings"]
	_owner_row.visible = owned
	_faction_row.visible = owned
	_refresh_palette()


func _refresh_owner_options() -> void:
	var sel := _owner_pick.selected
	_owner_pick.clear()
	_owner_pick.add_icon_item(Icons.swatch(14, ETheme.NEUTRAL_COLOR), "Neutral (creeps)")
	for p in doc.map.players:
		_owner_pick.add_icon_item(Icons.swatch(14, ETheme.player_color(p)), "Player %d" % (p + 1))
	_owner_pick.select(clampi(sel if sel >= 0 else 1, 0, _owner_pick.item_count - 1))
	var fsel := maxi(_faction_pick.selected, 0)
	_faction_pick.clear()
	_faction_pick.add_item("All factions")
	if repo != null:
		for f: String in repo.factions():
			_faction_pick.add_item(f.capitalize())
			_faction_pick.set_item_metadata(_faction_pick.item_count - 1, f)
	_faction_pick.select(mini(fsel, _faction_pick.item_count - 1))


## Rebuilds the inspector; map_editor_inspector.gd implements it.
func _rebuild_inspector() -> void:
	pass


# --- History, problems, meta ---

func _refresh_history() -> void:
	_history_list.clear()
	var i := _history_list.add_item("Opened map", Icons.get_icon("open", 14, ETheme.TEXT_DIM))
	for label in doc.history.labels():
		_history_list.add_item(label, Icons.get_icon("history", 14, ETheme.TEXT_DIM))
	var current := _history_list.item_count - 1
	for label in doc.history.redo_labels():
		var r := _history_list.add_item(label, Icons.get_icon("redo", 14, ETheme.TEXT_DIM))
		_history_list.set_item_custom_fg_color(r, Color(ETheme.TEXT_DIM, 0.6))
	_history_list.select(current)
	_history_list.ensure_current_is_visible()
	title_changed.emit()
	minimap.mark_dirty()


func _jump_history(index: int) -> void:
	# Row 0 is the opened map; row n is the state after step n.
	var current := doc.history.labels().size()
	while current > index and doc.history.undo():
		current -= 1
	while current < index and doc.history.redo():
		current += 1
	_refresh_history()


func _on_map_changed(what: String, _rect: Rect2i) -> void:
	minimap.mark_dirty()
	if what == "objects" and not _rebuilding_inspector and doc.selection.size() == 1 and not doc.is_editing():
		_rebuild_inspector()
	if what == "meta":
		_load_meta()
		_refresh_owner_options()


func _on_map_replaced() -> void:
	minimap.set_map(doc.map)
	_refresh_terrain_list()
	_refresh_owner_options()
	_load_meta()
	_set_category(_category, false)
	_rebuild_inspector()
	_refresh_history()
	_validate()
	title_changed.emit()


func _refresh_terrain_list() -> void:
	_terrain_list.clear()
	for i in doc.map.terrain_types.size():
		var t: Dictionary = doc.map.terrain_types[i]
		var idx := _terrain_list.add_item("%s" % t.get("name", t["id"]), Icons.swatch(18, Color(str(t.get("color", "#808080")))))
		var paths: Array = t.get("pathing", [])
		var water_note := "\nWater shows where the ground is below water level: paint, then Lower." if not paths.has("ground") else ""
		_terrain_list.set_item_tooltip(idx, "%s\nWalkable: %s · Buildable: %s · Diggable: %s · Speed ×%s" % [t["id"],
			"yes" if paths.has("ground") else "flyers only", "yes" if t.get("buildable", false) else "no",
			"yes" if t.get("diggable", false) else "no", t.get("speed", 1.0)] + water_note)
	_terrain_list.select(clampi(view.paint_index, 0, _terrain_list.item_count - 1))


func _load_meta() -> void:
	(_meta_fields["name"] as LineEdit).text = doc.map.name
	(_meta_fields["id"] as LineEdit).text = doc.map.id
	(_meta_fields["author"] as LineEdit).text = doc.map.author
	(_meta_fields["description"] as TextEdit).text = doc.map.description
	(_meta_fields["players"] as SpinBox).set_value_no_signal(doc.map.players)
	(_meta_fields["size"] as Label).text = "%d × %d cells · %d × %d m" % [doc.map.width, doc.map.height,
		doc.map.world_size().x, doc.map.world_size().y]


func _on_meta_edited(key: String, field: Control) -> void:
	var value: String = (field as LineEdit).text if field is LineEdit else (field as TextEdit).text
	value = value.strip_edges()
	if value == str(doc.map.get(key)):
		return
	if key == "id" and not MapData._is_id(value):
		status.emit("Map id must be lowercase snake_case, e.g. twin_hollows")
		_load_meta()
		return
	doc.edit("Set map %s" % key, func() -> void:
		doc.map.set(key, value)
		doc.map_changed.emit("meta", Rect2i()))
	title_changed.emit()


func data_ids() -> Dictionary:
	var ids := {"units": {}, "buildings": {}, "factions": {}, "tunnel_buildings": {}, "air_units": {}}
	if repo == null:
		return ids
	for u: String in repo.ids("unit"):
		ids["units"][u] = true
		if repo.get_data("unit", u).get("movement") == "air":
			ids["air_units"][u] = true
	for b: String in repo.ids("building"):
		ids["buildings"][b] = true
		if repo.get_data("building", b).has("tunnel"):
			ids["tunnel_buildings"][b] = true
	for f: String in repo.ids("faction"):
		ids["factions"][f] = true
	return ids


## Returns the problem count.
func _validate() -> int:
	_problems.clear()
	var problems := doc.problems(data_ids())
	if problems.is_empty():
		var ok := _problems.add_item("No problems found", Icons.get_icon("check", 16, ETheme.OK))
		_problems.set_item_tooltip(ok, "This map passes the same checks as tools/validate_maps.py and will load in the game.")
	for p in problems:
		var i := _problems.add_item(p, Icons.get_icon("warning", 16, ETheme.WARN))
		_problems.set_item_tooltip(i, p)
	return problems.size()


func _on_hover(w: Vector2, valid: bool) -> void:
	if not valid:
		hover.emit("")
		return
	var t := doc.map.terrain_type_at(w)
	hover.emit("x %.1f  y %.1f   ·   height %.2f   ·   %s" % [w.x, w.y, doc.map.height_at(w), t.get("name", t["id"])])


# --- Commands used by the shell (menus and shortcuts) ---

func delete_selection() -> void:
	if doc.selection.is_empty():
		return
	var n := doc.selection.size()
	doc.edit("Delete %d object(s)" % n, func() -> void: doc.delete_objects(doc.selection.duplicate()))
	status.emit("Deleted %d object(s)" % n)


func duplicate_selection() -> void:
	var src := doc.selection.filter(func(s: int) -> bool: return s > 0 and doc.kind_of(s) != "creep_camps")
	if src.is_empty():
		return
	doc.begin_edit("Duplicate %d object(s)" % src.size())
	var fresh: Array[int] = []
	for sid: int in src:
		var o := doc.object(sid).duplicate(true)
		var list := doc.kind_of(sid)
		o.erase("id")
		o.erase("linked_to")
		o.erase("tunnel_id")
		o["x"] = MapDocument._round_pos(minf(float(o["x"]) + 2.0, doc.map.world_size().x))
		o["y"] = MapDocument._round_pos(minf(float(o["y"]) + 2.0, doc.map.world_size().y))
		fresh.append(doc.add_object(list, o))
	doc.commit_edit()
	doc.set_selection(fresh)
	status.emit("Duplicated %d object(s)" % fresh.size())


func link_selected_tunnels() -> void:
	var b := doc.selection.filter(func(s: int) -> bool: return doc.kind_of(s) == "buildings")
	if b.size() != 2:
		status.emit("Select exactly two tunnel entrances to link them")
		return
	doc.edit("Link tunnel", func() -> void: doc.link_tunnel(b[0], b[1]))
	status.emit("Linked entrances #%d and #%d" % [b[0], b[1]])


func frame_selection() -> void:
	if doc.selection.is_empty():
		view.frame_all()
		return
	var c := Vector2.ZERO
	for sid in doc.selection:
		var o := doc.object(sid)
		c += Vector2(o["x"], o["y"])
	view.focus_on(c / doc.selection.size())
	view.rig.set_distance(28.0)


func toggle_grid() -> void:
	var cb: CheckBox = _meta_fields["grid_toggle"]
	cb.button_pressed = not cb.button_pressed


func resize_brush(delta: float) -> void:
	_size_slider.value = clampf(_size_slider.value + delta, _size_slider.min_value, _size_slider.max_value)


func select_brush_index(i: int) -> void:
	if i >= 0 and i < BRUSHES.size():
		_select_brush(BRUSHES[i][0])


func set_category(cat: String) -> void:
	_set_category(cat)


func undo() -> void:
	if doc.history.undo():
		status.emit("Undid: %s" % doc.history.redo_label())


func redo() -> void:
	if doc.history.redo():
		status.emit("Redid: %s" % doc.history.undo_label())


func is_dirty() -> bool:
	return doc.history.is_dirty()


func problem_count() -> int:
	return _validate()


func file_label() -> String:
	return Paths.relative(doc.path) if not doc.path.is_empty() else "%s (unsaved)" % doc.map.id
