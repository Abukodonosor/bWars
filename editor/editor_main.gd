## Bug Wars Editor: the window shell around the three modules (Map, Data,
## Tech Tree). Owns menus, shortcuts, saving, dialogs, the status bar and
## "Play from here".
##
## Launch:  godot --path client res://editor/editor_main.tscn
extends Control

const ETheme = preload("res://editor/ui/editor_theme.gd")
const Icons = preload("res://editor/ui/icons.gd")
const W = preload("res://editor/ui/widgets.gd")
const Paths = preload("res://editor/core/paths.gd")
const JsonSchema = preload("res://editor/core/json_schema.gd")
const DataRepo = preload("res://editor/core/data_repo.gd")
const History = preload("res://editor/core/history.gd")
const MapEditor = preload("res://editor/map/map_editor.gd")
const MapData = preload("res://sim/map_data.gd")
const DataEditor = preload("res://editor/data/data_editor.gd")
const TechGraph = preload("res://editor/graph/tech_graph.gd")

enum Module { MAP, DATA, GRAPH }

const DEFAULT_MAP := "twin_hollows.json"

var repo: DataRepo
var data_history := History.new()
var map_editor: MapEditor
var data_editor: DataEditor
var tech_graph: TechGraph
var module: Module = Module.MAP

var _module_buttons: Array[Button] = []
var _stack: Control
var _undo_btn: Button
var _redo_btn: Button
var _status: Label
var _hover: Label
var _file_label: Label
var _problems_btn: Button
var _status_time := 0.0
var _play_settings := {"you": "ants", "ai": "spiders", "from_camera": true, "sandbox": true}
var _play_popup: PopupPanel
var _play_opts_btn: Button
var _confirm: ConfirmationDialog
var _pending_after_confirm: Callable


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


func _process(delta: float) -> void:
	if _status_time > 0.0:
		_status_time -= delta
		_status.modulate.a = clampf(_status_time / 1.5, 0.35, 1.0)


func show_status(text: String) -> void:
	_status.text = text
	_status_time = 6.0
	_status.modulate.a = 1.0


func set_module(m: int) -> void:
	module = m as Module
	map_editor.visible = module == Module.MAP
	data_editor.visible = module == Module.DATA
	tech_graph.visible = module == Module.GRAPH
	_module_buttons[m].button_pressed = true
	map_editor.view.rig.keyboard_enabled = module == Module.MAP
	if module == Module.GRAPH:
		tech_graph.refresh()
	elif module == Module.DATA:
		data_editor.refresh()
	_hover.text = ""
	_refresh_chrome()


func _history() -> History:
	return map_editor.doc.history if module == Module.MAP else data_history


func _refresh_chrome() -> void:
	var h := _history()
	_undo_btn.disabled = not h.can_undo()
	_redo_btn.disabled = not h.can_redo()
	_undo_btn.tooltip_text = "Undo %s  (Ctrl+Z)" % h.undo_label() if h.can_undo() else "Nothing to undo"
	_redo_btn.tooltip_text = "Redo %s  (Ctrl+Y)" % h.redo_label() if h.can_redo() else "Nothing to redo"
	var dirty := map_editor.is_dirty() if module == Module.MAP else repo.is_dirty()
	if module == Module.MAP:
		_file_label.text = "maps · %s%s" % [map_editor.file_label().trim_prefix("maps/"), "  ●" if dirty else ""]
		var n := map_editor.problem_count()
		_set_problems(n, "map")
	else:
		_file_label.text = "data/%s" % ("  ●  unsaved changes" if dirty else "  saved")
		var n := 0
		for t: String in DataRepo.EDITABLE:
			n += repo.invalid_ids(t).size()
		_set_problems(n, "record")
	var title := "Bug Wars Editor · %s%s" % [map_editor.doc.map.name if module == Module.MAP else "Game data", " *" if dirty else ""]
	if is_inside_tree() and get_window() != null:
		get_window().title = title


func _set_problems(n: int, noun: String) -> void:
	if n == 0:
		_problems_btn.text = "Valid"
		_problems_btn.icon = Icons.get_icon("check", 14, ETheme.OK)
		_problems_btn.add_theme_color_override("font_color", ETheme.OK)
	else:
		_problems_btn.text = "%d %s problem%s" % [n, noun, "" if n == 1 else "s"]
		_problems_btn.icon = Icons.get_icon("warning", 14, ETheme.WARN)
		_problems_btn.add_theme_color_override("font_color", ETheme.WARN)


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


func undo() -> void:
	if module == Module.MAP:
		map_editor.undo()
	elif data_history.undo():
		show_status("Undid: %s" % data_history.redo_label())
		data_editor.refresh()
		tech_graph.refresh()
	_refresh_chrome()


func redo() -> void:
	if module == Module.MAP:
		map_editor.redo()
	elif data_history.redo():
		show_status("Redid: %s" % data_history.undo_label())
		data_editor.refresh()
		tech_graph.refresh()
	_refresh_chrome()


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


# --- Saving ---

func save_current() -> void:
	if module == Module.MAP:
		if map_editor.doc.path.is_empty():
			save_map_as()
			return
		_save_map(map_editor.doc.path)
	else:
		save_data()


func _save_map(path: String) -> void:
	var problems := map_editor.problem_count()
	var err := map_editor.doc.save_file(path)
	if not err.is_empty():
		show_status(err)
		return
	show_status("Saved %s%s" % [Paths.relative(path), "" if problems == 0 else "  (with %d problem(s), see the Map tab)" % problems])
	_refresh_chrome()


func save_map_as() -> void:
	var d := FileDialog.new()
	d.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	d.access = FileDialog.ACCESS_FILESYSTEM
	d.current_dir = Paths.maps_dir()
	d.current_file = "%s.json" % map_editor.doc.map.id
	d.filters = PackedStringArray(["*.json ; Bug Wars map"])
	d.title = "Save Map As"
	d.file_selected.connect(func(p: String) -> void:
		var stem := p.get_file().get_basename()
		if MapData._is_id(stem) and stem != map_editor.doc.map.id:
			map_editor.doc.edit("Set map id", func() -> void: map_editor.doc.map.id = stem)
		_save_map(p)
		d.queue_free())
	d.canceled.connect(d.queue_free)
	add_child(d)
	d.popup_centered_ratio(0.6)


func save_data() -> void:
	var bad := 0
	for t: String in DataRepo.EDITABLE:
		bad += repo.invalid_ids(t).size()
	var res := repo.save()
	if not res["errors"].is_empty():
		show_status("Save failed: %s" % res["errors"][0])
		return
	data_history.mark_saved()
	var written: Array = res["written"]
	if written.is_empty():
		show_status("Data already saved")
	else:
		show_status("Saved %d data file(s): %s%s" % [written.size(), ", ".join(PackedStringArray(written.slice(0, 3))),
			"" if bad == 0 else "  ·  %d record(s) still have problems" % bad])
	_refresh_chrome()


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


# --- Play ---

const GAME_SCENE := "res://scenes/main.tscn"
const PLAYTEST_SCENE := "res://editor/playtest/playtest.tscn"


## The game client takes the same --map/--you/--ai arguments once it can
## start a match from a map (Agent C's client documents that usage line in
## game.gd). Until then Play falls back to the editor's own test scene.
static func client_supports_maps() -> bool:
	var script := "res://scripts/game.gd"
	return FileAccess.file_exists(script) and FileAccess.get_file_as_string(script).contains("--map=")

func open_play_settings() -> void:
	var w := 330
	var h := mini(int(_play_popup.get_contents_minimum_size().y) + 12, 320)
	var anchor := _play_opts_btn.global_position + Vector2(_play_opts_btn.size.x - w, _play_opts_btn.size.y + 6)
	_play_popup.popup(Rect2i(Vector2i(anchor), Vector2i(w, h)))


## Writes the current map to the user folder and launches the playtest scene
## in a new process, so a crash or a long match never costs editor state.
func play_from_here() -> void:
	var problems := map_editor.doc.problems(map_editor.data_ids())
	var blocking := problems.filter(func(p: String) -> bool: return not p.begins_with("only "))
	if not blocking.is_empty():
		set_module(Module.MAP)
		map_editor._tabs.current_tab = 2
		show_status("Fix the map problems before playing: %s" % blocking[0])
		return
	if repo.is_dirty():
		save_data()
	var test_path := Paths.user_dir().path_join("playtest_map.json")
	var f := FileAccess.open(test_path, FileAccess.WRITE)
	f.store_string(map_editor.doc.to_json())
	f.close()
	var scene := GAME_SCENE if client_supports_maps() else PLAYTEST_SCENE
	var args := PackedStringArray(["--path", Paths.client_dir(), scene, "--",
		"--map=%s" % test_path, "--you=%s" % _play_settings["you"], "--ai=%s" % _play_settings["ai"]])
	if _play_settings["sandbox"]:
		args.append("--sandbox")
	if _play_settings["from_camera"]:
		var p := map_editor.view.rig.position
		args.append("--focus=%.1f,%.1f" % [p.x, p.z])
	var pid := OS.create_process(OS.get_executable_path(), args)
	if pid <= 0:
		show_status("Could not start the test match")
	else:
		show_status("Test match started in the %s (%s vs AI %s)" % ["game client" if scene == GAME_SCENE else "editor test scene",
			_play_settings["you"], _play_settings["ai"]])


# --- Quit ---

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_request_quit()


func _request_quit() -> void:
	var dirty := map_editor.is_dirty() or repo.is_dirty()
	_confirm_discard(dirty, "You have unsaved changes (%s). Quit anyway?" % (
		"map and data" if map_editor.is_dirty() and repo.is_dirty() else ("map" if map_editor.is_dirty() else "data")),
		func() -> void: get_tree().quit())
