## Menus, map dialogs and quit handling of editor_main.gd (split out to keep
## files short). editor_main.gd extends this.
extends "editor_main_base.gd"


# --- Menus ---

func _on_file_menu(id: int) -> void:
	match id:
		0: new_map_dialog()
		1: open_map_dialog()
		2: save_current()
		3: save_map_as()
		4:
			_confirm_discard(repo.is_dirty(), "Discard unsaved data changes and reload data/ from disk?", func() -> void:
				repo.reload()
				data_history.clear()
				data_editor.refresh()
				tech_graph.refresh()
				show_status("Reloaded data/ from disk"))
		5: _request_quit()


func _on_edit_menu(id: int) -> void:
	match id:
		0: undo()
		1: redo()
		2:
			if module == Module.MAP:
				map_editor.duplicate_selection()
			else:
				data_editor.duplicate_current()
		3:
			if module == Module.MAP:
				map_editor.delete_selection()
			else:
				data_editor.delete_current()
		4: map_editor.link_selected_tunnels()


func _on_view_menu(id: int) -> void:
	match id:
		0, 1, 2: set_module(id)
		3: map_editor.frame_selection()
		4: map_editor.view.frame_all()
		5: map_editor.toggle_grid()


func _on_help_menu(id: int) -> void:
	var d := AcceptDialog.new()
	d.title = "Keyboard Shortcuts" if id == 0 else "Map Format"
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.fit_content = true
	rt.custom_minimum_size = Vector2(620, 0)
	if id == 0:
		rt.text = _shortcuts_text()
	else:
		rt.text = "[b]maps/<id>.json[/b], schema in [code]schema/map.schema.json[/code], full description in [code]docs/EDITOR.md[/code].\n\n" + \
			"Terrain is a grid of cells with per-vertex heights. Terrain types decide pathing ([i]ground[/i] / [i]air[/i]) and whether diggers can burrow.\n" + \
			"Placed objects (resources, buildings, units, creep camps, doodads, regions) each have a map-unique id. Tunnel entrances are buildings sharing a [code]tunnel_id[/code], each [code]linked_to[/code] the other.\n\n" + \
			"Validate from the command line: [code]python3 tools/validate_maps.py[/code]"
	d.add_child(rt)
	add_child(d)
	d.confirmed.connect(d.queue_free)
	d.canceled.connect(d.queue_free)
	d.popup_centered()


static func _shortcuts_text() -> String:
	var rows := [
		["General", ""], ["Ctrl+S", "Save (map, or data in the Data/Tech modules)"], ["Ctrl+Z / Ctrl+Y", "Undo / redo"],
		["Ctrl+1 / 2 / 3", "Map / Data / Tech Tree"], ["F5", "Play from here"], ["Ctrl+N / Ctrl+O", "New / open map"],
		["Map editor", ""], ["Q", "Select tool"], ["1 … 6", "Raise, lower, smooth, flatten, roughen, paint"],
		["[  ]", "Brush smaller / bigger (Ctrl+wheel)"], ["Shift+wheel", "Brush strength"],
		["U B R C T E", "Palette: units, buildings, resources, camps, tunnels, doodads"],
		["Del", "Delete selection"], ["Ctrl+D", "Duplicate selection"], ["L", "Link two selected tunnel entrances"],
		["F / Home", "Frame selection / whole map"], ["G", "Toggle cell grid"], ["WASD, middle-drag, wheel", "Move and zoom the camera"],
		["Esc / right-click", "Cancel placing or dragging"],
		["Data editor", ""], ["Ctrl+D", "Duplicate record"], ["Ctrl+F", "Search records"],
	]
	var out := "[table=2]"
	for r: Array in rows:
		if r[1] == "":
			out += "[cell][color=#e3a33b][b]%s[/b][/color][/cell][cell] [/cell]" % r[0]
		else:
			out += "[cell][code]%s[/code]    [/cell][cell]%s[/cell]" % [r[0], r[1]]
	return out + "[/table]"


# --- Map dialogs ---

func new_map_dialog() -> void:
	_confirm_discard(map_editor.is_dirty(), "Discard unsaved changes to this map?", _show_new_map)


func _show_new_map() -> void:
	var d := ConfirmationDialog.new()
	d.title = "New Map"
	d.ok_button_text = "Create"
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(380, 0)
	d.add_child(v)
	var name_e := LineEdit.new()
	name_e.text = "new_map"
	W.row(v, "Map id", name_e, "Lowercase snake_case; also the file name")
	var sizes := [48, 64, 96, 128, 160]
	var size_o := W.option(sizes.map(func(s: int) -> String: return "%d × %d cells" % [s, s]), 1)
	W.row(v, "Size", size_o)
	var players := W.spin(2, MapData.MAX_PLAYERS, 1, 2)
	W.row(v, "Players", players)
	var types := MapData.default_terrain_types()
	var base := OptionButton.new()
	for t in types:
		base.add_icon_item(Icons.swatch(14, Color(str(t["color"]))), str(t["name"]))
	W.row(v, "Base terrain", base)
	d.confirmed.connect(func() -> void:
		var id := name_e.text.strip_edges().to_lower().replace(" ", "_")
		if not MapData._is_id(id):
			id = "new_map"
		map_editor.doc.new_map(sizes[size_o.selected], sizes[size_o.selected], id, base.selected)
		map_editor.doc.map.players = int(players.value)
		map_editor.doc.map_changed.emit("meta", Rect2i())
		set_module(Module.MAP)
		show_status("New %d×%d map. Save with Ctrl+S." % [sizes[size_o.selected], sizes[size_o.selected]])
		d.queue_free())
	d.canceled.connect(d.queue_free)
	add_child(d)
	d.popup_centered()


func open_map_dialog() -> void:
	_confirm_discard(map_editor.is_dirty(), "Discard unsaved changes to this map?", _show_open_map)


func _show_open_map() -> void:
	var d := ConfirmationDialog.new()
	d.title = "Open Map"
	d.ok_button_text = "Open"
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(520, 320)
	d.add_child(v)
	var list := ItemList.new()
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.fixed_icon_size = Vector2i(16, 16)
	var paths: Array[String] = []
	for f in DirAccess.get_files_at(Paths.maps_dir()):
		if not f.ends_with(".json"):
			continue
		var p := Paths.maps_dir().path_join(f)
		var m: MapData = MapData.load_file(p)
		var label := "%s   ·   %s   ·   %d×%d, %d players" % [m.name, f, m.width, m.height, m.players] if m.is_valid() else "%s   ·   (invalid map)" % f
		list.add_item(label, Icons.get_icon("map", 16, ETheme.ACCENT if m.is_valid() else ETheme.ERROR))
		paths.append(p)
	v.add_child(W.dim_label("Maps in maps/"))
	v.add_child(list)
	var open := func(i: int) -> void:
		if i < 0:
			return
		var err := map_editor.doc.load_file(paths[i])
		show_status(err if not err.is_empty() else "Opened %s" % Paths.relative(paths[i]))
		set_module(Module.MAP)
		d.queue_free()
	list.item_activated.connect(open)
	d.confirmed.connect(func() -> void:
		var sel := list.get_selected_items()
		open.call(sel[0] if not sel.is_empty() else -1))
	d.canceled.connect(d.queue_free)
	add_child(d)
	if list.item_count > 0:
		list.select(0)
	d.popup_centered()


func _build_dialogs() -> void:
	_confirm = ConfirmationDialog.new()
	_confirm.title = "Unsaved changes"
	_confirm.ok_button_text = "Discard"
	_confirm.confirmed.connect(func() -> void:
		if _pending_after_confirm.is_valid():
			_pending_after_confirm.call())
	add_child(_confirm)
	_play_popup = PopupPanel.new()
	_play_popup.add_theme_stylebox_override("panel", ETheme.box(ETheme.PANEL, 6, ETheme.BORDER, 1, 12, 10))
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(300, 0)
	_play_popup.add_child(v)
	var s := W.section(v, "Test match")
	var factions := repo.ids("faction")
	for key: Array in [["you", "You play"], ["ai", "AI plays"]]:
		var o := W.option(factions.map(func(f: String) -> String: return f.capitalize()), maxi(factions.find(_play_settings[key[0]]), 0))
		o.item_selected.connect(func(i: int) -> void: _play_settings[key[0]] = factions[i])
		W.row(s, key[1], o)
	var cam := CheckBox.new()
	cam.text = "Start the camera where the editor camera is"
	cam.button_pressed = true
	cam.toggled.connect(func(on: bool) -> void: _play_settings["from_camera"] = on)
	s.add_child(cam)
	var sandbox := CheckBox.new()
	sandbox.text = "Sandbox: start with tier-1 mutation buildings"
	sandbox.tooltip_text = "The sim cannot construct buildings yet, so without this a match only has the faction's start buildings"
	sandbox.button_pressed = true
	sandbox.toggled.connect(func(on: bool) -> void: _play_settings["sandbox"] = on)
	s.add_child(sandbox)
	var note := W.dim_label("You are player 1, the AI is player 2. A map slot with a fixed faction overrides these.")
	# Wrapped labels need a width, or the popup measures them one word per line.
	note.custom_minimum_size.x = 300
	s.add_child(note)
	add_child(_play_popup)


func _confirm_discard(dirty: bool, question: String, then: Callable) -> void:
	if not dirty:
		then.call()
		return
	_pending_after_confirm = then
	_confirm.dialog_text = question
	_confirm.popup_centered()


# --- Quit ---

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_request_quit()


func _request_quit() -> void:
	var dirty := map_editor.is_dirty() or repo.is_dirty()
	_confirm_discard(dirty, "You have unsaved changes (%s). Quit anyway?" % (
		"map and data" if map_editor.is_dirty() and repo.is_dirty() else ("map" if map_editor.is_dirty() else "data")),
		func() -> void: get_tree().quit())
