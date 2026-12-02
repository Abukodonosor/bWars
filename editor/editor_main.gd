## Bug Wars Editor: the window shell around the three modules (Map, Data,
## Tech Tree). Owns menus, shortcuts, saving, dialogs, the status bar and
## "Play from here".
##
## Launch:  godot --path client res://editor/editor_main.tscn
extends "editor_main_dialogs.gd"

func _ready() -> void:
	get_tree().set_auto_accept_quit(false)
	theme = ETheme.build()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var schemas: JsonSchema = JsonSchema.load_dir(Paths.schema_dir())
	repo = DataRepo.open(Paths.data_dir(), schemas)
	var bg := ColorRect.new()
	bg.color = ETheme.BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 0)
	add_child(root)
	root.add_child(_build_top_bar())
	_stack = Control.new()
	_stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_stack)
	map_editor = MapEditor.new()
	map_editor.setup(repo)
	data_editor = DataEditor.new()
	data_editor.setup(repo, data_history)
	tech_graph = TechGraph.new()
	tech_graph.setup(repo, data_history)
	for m: Control in [map_editor, data_editor, tech_graph]:
		m.set_anchors_preset(Control.PRESET_FULL_RECT)
		_stack.add_child(m)
		m.status.connect(show_status)
		m.title_changed.connect(_refresh_chrome)
	map_editor.hover.connect(func(t: String) -> void: _hover.text = t)
	tech_graph.open_record.connect(func(t: String, id: String) -> void:
		set_module(Module.DATA)
		data_editor.select_record(t, id))
	data_history.changed.connect(_refresh_chrome)
	repo.changed.connect(func(_t: String, _id: String) -> void: _refresh_chrome())
	root.add_child(_build_status_bar())
	_build_dialogs()
	var startup := Paths.maps_dir().path_join(DEFAULT_MAP)
	if FileAccess.file_exists(startup):
		var err := map_editor.doc.load_file(startup)
		if not err.is_empty():
			show_status(err)
	set_module(Module.MAP)
	if not repo.load_errors.is_empty():
		show_status("Data load problems: %s" % repo.load_errors[0])
	else:
		show_status("Ready. %d units, %d buildings, %d mutations loaded from data/." % [
			repo.ids("unit").size(), repo.ids("building").size(), repo.ids("mutation").size()])


# --- Chrome ---

func _build_top_bar() -> Control:
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", ETheme.box(Color("#17181b"), 0, ETheme.BORDER, 0, 8, 5))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	bar.add_child(h)
	var logo := Label.new()
	logo.text = "BUG WARS"
	logo.add_theme_color_override("font_color", ETheme.ACCENT)
	logo.add_theme_font_size_override("font_size", 15)
	h.add_child(logo)
	var sub := Label.new()
	sub.text = "Editor"
	sub.add_theme_color_override("font_color", ETheme.TEXT_DIM)
	h.add_child(sub)
	h.add_child(VSeparator.new())
	h.add_child(_build_menus())
	h.add_child(VSeparator.new())
	var group := ButtonGroup.new()
	for m: Array in [["Map", "map", "Map editor  (Ctrl+1)"], ["Data", "table", "Data editor  (Ctrl+2)"],
			["Tech Tree", "graph", "Mutation / tech graph  (Ctrl+3)"]]:
		var b := Button.new()
		b.text = m[0]
		b.icon = Icons.get_icon(m[1], 16)
		b.toggle_mode = true
		b.button_group = group
		b.tooltip_text = m[2]
		b.focus_mode = Control.FOCUS_NONE
		var idx := _module_buttons.size()
		b.pressed.connect(func() -> void: set_module(idx))
		h.add_child(b)
		_module_buttons.append(b)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(spacer)
	_undo_btn = W.icon_button("undo", "Undo  (Ctrl+Z)")
	_undo_btn.pressed.connect(undo)
	h.add_child(_undo_btn)
	_redo_btn = W.icon_button("redo", "Redo  (Ctrl+Y)")
	_redo_btn.pressed.connect(redo)
	h.add_child(_redo_btn)
	var save := W.icon_button("save", "Save  (Ctrl+S)", false, "Save")
	save.pressed.connect(save_current)
	h.add_child(save)
	h.add_child(VSeparator.new())
	var play := W.primary_button("Play from here", "play", "Save a test copy and start a 1v1 against the AI, camera where you are now  (F5)",
		Color("#5fb865"))
	play.pressed.connect(play_from_here)
	h.add_child(play)
	_play_opts_btn = W.icon_button("layout", "Test match settings: factions, camera, sandbox")
	_play_opts_btn.pressed.connect(open_play_settings)
	h.add_child(_play_opts_btn)
	return bar


func _build_menus() -> MenuBar:
	var mb := MenuBar.new()
	mb.flat = true
	var file := PopupMenu.new()
	file.name = "File"
	file.add_item("New Map…", 0, KEY_MASK_CTRL | KEY_N)
	file.add_item("Open Map…", 1, KEY_MASK_CTRL | KEY_O)
	file.add_separator()
	file.add_item("Save", 2, KEY_MASK_CTRL | KEY_S)
	file.add_item("Save Map As…", 3, KEY_MASK_CTRL | KEY_MASK_SHIFT | KEY_S)
	file.add_separator()
	file.add_item("Reload Data from Disk", 4)
	file.add_separator()
	file.add_item("Quit", 5, KEY_MASK_CTRL | KEY_Q)
	file.id_pressed.connect(_on_file_menu)
	mb.add_child(file)
	var edit := PopupMenu.new()
	edit.name = "Edit"
	edit.add_item("Undo", 0, KEY_MASK_CTRL | KEY_Z)
	edit.add_item("Redo", 1, KEY_MASK_CTRL | KEY_Y)
	edit.add_separator()
	edit.add_item("Duplicate", 2, KEY_MASK_CTRL | KEY_D)
	edit.add_item("Delete", 3, KEY_DELETE)
	edit.add_item("Link Tunnel Pair", 4, KEY_L)
	edit.id_pressed.connect(_on_edit_menu)
	mb.add_child(edit)
	var view := PopupMenu.new()
	view.name = "View"
	view.add_item("Map Editor", 0, KEY_MASK_CTRL | KEY_1)
	view.add_item("Data Editor", 1, KEY_MASK_CTRL | KEY_2)
	view.add_item("Tech Tree", 2, KEY_MASK_CTRL | KEY_3)
	view.add_separator()
	view.add_item("Frame Selection", 3, KEY_F)
	view.add_item("Frame Whole Map", 4, KEY_HOME)
	view.add_item("Toggle Grid", 5, KEY_G)
	view.id_pressed.connect(_on_view_menu)
	mb.add_child(view)
	var test := PopupMenu.new()
	test.name = "Test"
	test.add_item("Play from Here", 0, KEY_F5)
	test.add_item("Check Map", 1)
	test.id_pressed.connect(func(id: int) -> void:
		if id == 0:
			play_from_here()
		else:
			set_module(Module.MAP)
			map_editor._tabs.current_tab = 2)
	mb.add_child(test)
	var help := PopupMenu.new()
	help.name = "Help"
	help.add_item("Keyboard Shortcuts", 0, KEY_F1)
	help.add_item("About Map Format", 1)
	help.id_pressed.connect(_on_help_menu)
	mb.add_child(help)
	return mb


func _build_status_bar() -> Control:
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", ETheme.box(Color("#17181b"), 0, ETheme.BORDER, 0, 10, 3))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	bar.add_child(h)
	_status = Label.new()
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.clip_text = true
	_status.add_theme_font_size_override("font_size", 12)
	h.add_child(_status)
	_hover = Label.new()
	_hover.add_theme_font_size_override("font_size", 12)
	_hover.add_theme_color_override("font_color", ETheme.TEXT_DIM)
	h.add_child(_hover)
	h.add_child(VSeparator.new())
	_problems_btn = Button.new()
	_problems_btn.flat = true
	_problems_btn.focus_mode = Control.FOCUS_NONE
	_problems_btn.add_theme_font_size_override("font_size", 12)
	_problems_btn.tooltip_text = "Validation status. Click to see the problems."
	_problems_btn.pressed.connect(func() -> void:
		if module == Module.MAP:
			map_editor._tabs.current_tab = 2
		else:
			set_module(Module.DATA)
			data_editor.show_first_invalid())
	h.add_child(_problems_btn)
	h.add_child(VSeparator.new())
	_file_label = Label.new()
	_file_label.add_theme_font_size_override("font_size", 12)
	_file_label.add_theme_color_override("font_color", ETheme.TEXT_DIM)
	h.add_child(_file_label)
	return bar


# --- Shortcuts ---

func _shortcut_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo and not event.keycode in [KEY_BRACKETLEFT, KEY_BRACKETRIGHT]:
		return
	var k := event as InputEventKey
	var focus := get_viewport().gui_get_focus_owner()
	var typing := focus is LineEdit or focus is TextEdit or (focus != null and focus.get_parent() is SpinBox)
	if k.ctrl_pressed or k.meta_pressed:
		var handled := true
		match k.keycode:
			KEY_S:
				if k.shift_pressed:
					save_map_as()
				else:
					save_current()
			KEY_Z:
				if typing:
					return
				if k.shift_pressed:
					redo()
				else:
					undo()
			KEY_Y:
				if typing:
					return
				redo()
			KEY_N: new_map_dialog()
			KEY_O: open_map_dialog()
			KEY_D:
				if module == Module.MAP:
					map_editor.duplicate_selection()
				elif module == Module.DATA:
					data_editor.duplicate_current()
			KEY_1: set_module(Module.MAP)
			KEY_2: set_module(Module.DATA)
			KEY_3: set_module(Module.GRAPH)
			KEY_Q: _request_quit()
			_: handled = false
		if handled:
			get_viewport().set_input_as_handled()
		return
	if k.keycode == KEY_F5:
		play_from_here()
		get_viewport().set_input_as_handled()
		return
	if k.keycode == KEY_F1:
		_on_help_menu(0)
		get_viewport().set_input_as_handled()
		return
	if typing or module != Module.MAP:
		return
	var handled := true
	match k.keycode:
		KEY_DELETE, KEY_BACKSPACE: map_editor.delete_selection()
		KEY_F: map_editor.frame_selection()
		KEY_HOME: map_editor.view.frame_all()
		KEY_G: map_editor.toggle_grid()
		KEY_L: map_editor.link_selected_tunnels()
		KEY_BRACKETLEFT: map_editor.resize_brush(-0.5)
		KEY_BRACKETRIGHT: map_editor.resize_brush(0.5)
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6: map_editor.select_brush_index(k.keycode - KEY_1)
		KEY_U: map_editor.set_category("units")
		KEY_B: map_editor.set_category("buildings")
		KEY_R: map_editor.set_category("resources")
		KEY_C: map_editor.set_category("camps")
		KEY_N: map_editor.set_category("creeps")
		KEY_M: map_editor.set_category("mercs")
		KEY_X: map_editor.set_category("structures")
		KEY_T: map_editor.set_category("tunnels")
		KEY_E: map_editor.set_category("doodads")
		KEY_Q: map_editor._set_select_tool()
		_: handled = false
	if handled:
		get_viewport().set_input_as_handled()
