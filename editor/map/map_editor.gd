## Map editor module: tool palette (left), 3D view (centre), minimap,
## inspector and history (right). Palettes are generated from data/, so new
## units, buildings and tunnel types show up without editor changes.
extends "map_editor_inspector.gd"



func setup(data_repo) -> void:
	repo = data_repo


func _ready() -> void:
	add_theme_constant_override("separation", 1)
	_build_left()
	var center_right := HSplitContainer.new()
	center_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(center_right)
	view = MapView.new()
	view.repo = repo
	view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.custom_minimum_size = Vector2(400, 300)
	center_right.add_child(view)
	_build_right(center_right)
	view.set_document(doc)
	view.status.connect(func(t: String) -> void: status.emit(t))
	view.hover_changed.connect(_on_hover)
	view.tool_finished.connect(_on_tool_finished)
	doc.selection_changed.connect(_rebuild_inspector)
	doc.map_changed.connect(_on_map_changed)
	doc.map_replaced.connect(_on_map_replaced)
	doc.history.changed.connect(_refresh_history)
	minimap.view_rect = view.camera_ground_rect
	minimap.jump.connect(view.focus_on)
	_on_map_replaced()
	_select_brush(MapDocument.Brush.RAISE)
	_set_select_tool()


# --- Left dock ---

func _build_left() -> void:
	var dock := W.dock(300)
	dock.add_theme_stylebox_override("panel", ETheme.box(ETheme.PANEL, 0, ETheme.BORDER, 0, 0, 0))
	add_child(dock)
	_tabs = TabContainer.new()
	_tabs.tab_alignment = TabBar.ALIGNMENT_LEFT
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dock.add_child(_tabs)
	_tabs.add_child(_build_terrain_tab())
	_tabs.add_child(_build_objects_tab())
	_tabs.add_child(_build_map_tab())
	_tabs.set_tab_icon(0, Icons.get_icon("raise", 16))
	_tabs.set_tab_icon(1, Icons.get_icon("unit", 16))
	_tabs.set_tab_icon(2, Icons.get_icon("map", 16))
	_tabs.tab_changed.connect(func(i: int) -> void:
		view.show_regions = i == 1 and _category == "regions"
		if i == 0:
			_select_brush(view.brush)
		elif i == 1:
			_set_select_tool()
		else:
			_validate())


func _scroll_page(page_name: String) -> Array:
	var scroll := ScrollContainer.new()
	scroll.name = page_name
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	scroll.add_child(margin)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	margin.add_child(v)
	return [scroll, v]


func _build_terrain_tab() -> Control:
	var page := _scroll_page("Terrain")
	var v: VBoxContainer = page[1]
	var tools := W.section(v, "Tools")
	var grid := GridContainer.new()
	grid.columns = 3
	tools.add_child(grid)
	var group := ButtonGroup.new()
	for b: Array in BRUSHES:
		var btn := W.icon_button(b[1], "%s  [%s]" % [b[2], b[3]], true, b[2].split(" ")[0])
		btn.button_group = group
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.pressed.connect(_select_brush.bind(b[0]))
		grid.add_child(btn)
		_brush_buttons[b[0]] = btn
	var brush := W.section(v, "Brush")
	_size_slider = W.slider(brush, "Size", 0.5, 30.0, 0.5, view_brush_radius(),
		func(x: float) -> String: return String.num(x, 1), "Brush radius in world units  [ and ]  or Ctrl+wheel")
	_size_slider.value_changed.connect(func(x: float) -> void: view.brush_radius = x)
	_strength_slider = W.slider(brush, "Strength", 0.05, 1.0, 0.05, 0.5,
		func(x: float) -> String: return "%d%%" % roundi(x * 100), "How fast the brush works  Shift+wheel")
	_strength_slider.value_changed.connect(func(x: float) -> void: view.brush_strength = x)
	var types := W.section(v, "Terrain types")
	_terrain_list = ItemList.new()
	_terrain_list.auto_height = true
	_terrain_list.fixed_icon_size = Vector2i(18, 18)
	_terrain_list.tooltip_text = "Pick a terrain to paint with. Pathing and digging rules show in each tooltip."
	_terrain_list.item_selected.connect(func(i: int) -> void:
		view.paint_index = i
		_select_brush(MapDocument.Brush.PAINT))
	types.add_child(_terrain_list)
	var display := W.section(v, "Display")
	var grid_toggle := CheckBox.new()
	grid_toggle.text = "Show cell grid  (G)"
	grid_toggle.toggled.connect(func(on: bool) -> void: view.show_grid = on)
	display.add_child(grid_toggle)
	_meta_fields["grid_toggle"] = grid_toggle
	display.add_child(W.dim_label("Hold the left mouse button to sculpt. Middle-drag pans, wheel zooms, WASD moves the camera."))
	return page[0]


func view_brush_radius() -> float:
	return 6.0


func _build_objects_tab() -> Control:
	var page := _scroll_page("Objects")
	var v: VBoxContainer = page[1]
	var cats := W.section(v, "Palette")
	var grid := GridContainer.new()
	grid.columns = 4
	cats.add_child(grid)
	var group := ButtonGroup.new()
	for c: Array in CATEGORIES:
		var b := W.icon_button(c[1], c[2], true)
		b.button_group = group
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_set_category.bind(c[0]))
		grid.add_child(b)
		_category_buttons[c[0]] = b
	_owner_pick = W.option(["Neutral"])
	_owner_pick.tooltip_text = "Who owns placed units and buildings. Creeps are always neutral."
	_owner_pick.item_selected.connect(func(_i: int) -> void: _refresh_palette())
	_owner_row = W.row(cats, "Owner", _owner_pick, "", 64)
	_faction_pick = W.option(["All factions"])
	_faction_pick.item_selected.connect(func(_i: int) -> void: _refresh_palette())
	_faction_row = W.row(cats, "Faction", _faction_pick, "Filter the palette by faction", 64)
	_search = LineEdit.new()
	_search.placeholder_text = "Search palette…"
	_search.right_icon = Icons.get_icon("search", 16, ETheme.TEXT_DIM)
	_search.clear_button_enabled = true
	_search.text_changed.connect(func(_t: String) -> void: _refresh_palette())
	cats.add_child(_search)
	_palette = ItemList.new()
	_palette.custom_minimum_size.y = 330
	_palette.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_palette.fixed_icon_size = Vector2i(18, 18)
	_palette.item_selected.connect(_on_palette_pick)
	_palette.item_activated.connect(_on_palette_pick)
	cats.add_child(_palette)
	cats.add_child(W.dim_label("Click an entry, then click the map. Shift+click places several. Right-click or Esc stops."))
	return page[0]


func _build_map_tab() -> Control:
	var page := _scroll_page("Map")
	var v: VBoxContainer = page[1]
	var info := W.section(v, "Map properties")
	for f: Array in [["name", "Name", "Shown in the game lobby"], ["id", "Id", "File name and map id: lowercase snake_case"],
			["author", "Author", ""]]:
		var e := LineEdit.new()
		e.text_submitted.connect(func(_t: String) -> void: e.release_focus())
		e.focus_exited.connect(_on_meta_edited.bind(f[0], e))
		W.row(info, f[1], e, f[2], 70)
		_meta_fields[f[0]] = e
	var desc := TextEdit.new()
	desc.custom_minimum_size.y = 64
	desc.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	desc.focus_exited.connect(_on_meta_edited.bind("description", desc))
	W.row(info, "About", desc, "Description shown in the lobby", 70)
	_meta_fields["description"] = desc
	var players := W.spin(1, MapData.MAX_PLAYERS, 1, 2)
	players.value_changed.connect(func(x: float) -> void:
		if int(x) != doc.map.players:
			doc.edit("Set players", func() -> void:
				doc.map.players = int(x)
				doc.map_changed.emit("meta", Rect2i())))
	W.row(info, "Players", players, "Number of player slots", 70)
	_meta_fields["players"] = players
	var size_l := Label.new()
	size_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	size_l.custom_minimum_size.x = 120
	W.row(info, "Size", size_l, "", 70)
	_meta_fields["size"] = size_l
	var check := W.section(v, "Problems")
	_problems = ItemList.new()
	_problems.auto_height = true
	_problems.fixed_icon_size = Vector2i(16, 16)
	check.add_child(_problems)
	var revalidate := Button.new()
	revalidate.text = "Check map"
	revalidate.icon = Icons.get_icon("check", 16)
	revalidate.tooltip_text = "Run the same checks as tools/validate_maps.py"
	revalidate.pressed.connect(_validate)
	check.add_child(revalidate)
	return page[0]


# --- Right dock ---

func _build_right(parent: Control) -> void:
	var dock := W.dock(300)
	dock.add_theme_stylebox_override("panel", ETheme.box(ETheme.PANEL, 0, ETheme.BORDER, 0, 10, 10))
	parent.add_child(dock)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	dock.add_child(v)
	var mm := W.section(v, "Minimap")
	minimap = Minimap.new()
	minimap.custom_minimum_size = Vector2(280, 280)
	mm.add_child(minimap)
	var props := W.section(v, "Properties")
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size.y = 220
	props.get_parent().size_flags_vertical = Control.SIZE_EXPAND_FILL
	props.size_flags_vertical = Control.SIZE_EXPAND_FILL
	props.add_child(scroll)
	_inspector = VBoxContainer.new()
	_inspector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_inspector)
	var hist := W.section(v, "History")
	_history_list = ItemList.new()
	_history_list.custom_minimum_size.y = 150
	_history_list.fixed_icon_size = Vector2i(14, 14)
	_history_list.tooltip_text = "Click a step to undo or redo back to it"
	_history_list.item_clicked.connect(func(i: int, _p: Vector2, _b: int) -> void: _jump_history(i))
	hist.add_child(_history_list)
