## Mutation / tech graph: unit -> [building] -> unit for one faction.
##
## Unit nodes are the units; each mutation is a node titled by the building it
## happens in, with its cost and time editable in place. Drag from a unit's
## right port to another unit's left port to create a mutation; drag between
## a unit and a mutation to re-point it. All edits are DataRepo records in the
## shared data history, so Ctrl+Z works here and in the data editor alike.
## Node positions are editor-only and live in the user folder, not in data/.
extends "tech_graph_view.gd"


func setup(r, h) -> void:
	repo = r
	history = h


func _ready() -> void:
	add_theme_constant_override("separation", 0)
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", ETheme.box(Color("#1f2125"), 0, ETheme.BORDER, 0, 10, 6))
	add_child(bar)
	var h := HBoxContainer.new()
	bar.add_child(h)
	var l := Label.new()
	l.text = "Faction"
	l.add_theme_color_override("font_color", ETheme.TEXT_DIM)
	h.add_child(l)
	_faction_pick = OptionButton.new()
	_faction_pick.custom_minimum_size.x = 150
	_faction_pick.item_selected.connect(func(i: int) -> void:
		faction = _faction_pick.get_item_metadata(i)
		refresh())
	h.add_child(_faction_pick)
	var relayout := Button.new()
	relayout.text = "Auto layout"
	relayout.icon = Icons.get_icon("layout", 16)
	relayout.tooltip_text = "Arrange by mutation depth: base units left, the deepest mutations right"
	relayout.pressed.connect(func() -> void:
		_layout.erase(faction)
		_save_layout()
		refresh())
	h.add_child(relayout)
	var fit := Button.new()
	fit.text = "Fit"
	fit.icon = Icons.get_icon("frame", 16)
	fit.tooltip_text = "Zoom to show the whole tree"
	fit.pressed.connect(_fit)
	h.add_child(fit)
	var hint := W.dim_label("Drag from a unit's right port to another unit to add a mutation. Edit cost and time in place. Del removes a mutation. Double-click a node to open it in the data editor.")
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.autowrap_mode = TextServer.AUTOWRAP_OFF
	hint.clip_text = true
	h.add_child(hint)
	_graph = GraphEdit.new()
	_graph.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_graph.right_disconnects = true
	_graph.snapping_distance = 20
	_graph.minimap_enabled = true
	_graph.minimap_size = Vector2(200, 120)
	_graph.show_arrange_button = false
	# Our toolbar has Fit and Auto layout; the built-in menu covered the first node.
	_graph.show_menu = false
	_graph.connection_lines_curvature = 0.45
	_graph.connection_lines_thickness = 3.0
	_graph.connection_lines_antialiased = true
	_graph.add_valid_connection_type(0, 0)
	_graph.connection_request.connect(_on_connect)
	_graph.disconnection_request.connect(_on_disconnect)
	_graph.delete_nodes_request.connect(_on_delete_nodes)
	_graph.end_node_move.connect(_remember_positions)
	add_child(_graph)
	_load_layout()
	_built = true
	_refresh_factions()
	refresh()


func _refresh_factions() -> void:
	_faction_pick.clear()
	for f: String in repo.ids("faction"):
		_faction_pick.add_item(str(repo.get_data("faction", f).get("name", f)))
		_faction_pick.set_item_metadata(_faction_pick.item_count - 1, f)
	if faction.is_empty() and _faction_pick.item_count > 0:
		faction = _faction_pick.get_item_metadata(0)
	for i in _faction_pick.item_count:
		if _faction_pick.get_item_metadata(i) == faction:
			_faction_pick.select(i)



# --- Layout persistence (editor-only) ---

func _layout_path() -> String:
	return Paths.user_dir().path_join("tech_graph_layout.json")


func _load_layout() -> void:
	var r := JsonIO.read_file(_layout_path())
	_layout = r["value"] if r["ok"] and r["value"] is Dictionary else {}


func _save_layout() -> void:
	JsonIO.write_file(_layout_path(), _layout, JsonIO.STYLE_MAP)


func _remember_positions() -> void:
	var saved: Dictionary = _layout.get_or_add(faction, {})
	for c in _graph.get_children():
		if c is GraphNode:
			var key := ("u:" if c.name.begins_with("u_") else "m:") + str(c.name).substr(2)
			saved[key] = [snappedf(c.position_offset.x, 1.0), snappedf(c.position_offset.y, 1.0)]
	saved["_view"] = true
	_save_layout()


func duplicate_current() -> void:
	pass


func delete_current() -> void:
	var sel: Array[StringName] = []
	for c in _graph.get_children():
		if c is GraphNode and c.selected:
			sel.append(c.name)
	_on_delete_nodes(sel)


func show_first_invalid() -> void:
	pass
