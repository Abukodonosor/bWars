## The Race Tech Map screen: one race's whole tree left to right (Workers ->
## Buildings in swim lanes -> Mutation steps -> Soldiers -> Elites ->
## Capital and Heroes), identical nodes with pictures, routed edges, live
## states in a match (static in the menu). Click a node: its full path from
## the worker lights up and the rest dims. Fold arrows, search (Ctrl+F),
## an overview map, Fit (Home, auto on open), smooth wheel zoom, middle
## drag and arrow-key pan, a collapsible legend.
##
##   var v := TechMapView.new(); v.data = data; v.world = world (or null)
##   v.sides = Sources.sides_for(data, "ants"); add_child(v); v.open()
extends Control

signal closed

const GameData = preload("res://sim/game_data.gd")
const Style = preload("res://scripts/ui/menu_style.gd")
const GraphModel = preload("graph_model.gd")
const Lanes = preload("lanes.gd")
const Fold = preload("fold.gd")
const LiveState = preload("live_state.gd")
const PortraitCache = preload("portrait_cache.gd")
const NodeView = preload("node_view.gd")
const EdgeCanvas = preload("edge_canvas.gd")
const OverviewMap = preload("overview_map.gd")
const PanZoom = preload("pan_zoom.gd")
const TooltipText = preload("tooltip_text.gd")
const Legend = preload("legend.gd")
const Sources = preload("techmap_sources.gd")
const MapBuilder = preload("map_builder.gd")
const MapInput = preload("map_input.gd")

var data: GameData
## null in the main menu: no live states.
var world = null
var local_player := 0
## [{"faction", "species", "name"}]; the picker lists these.
var sides: Array[Dictionary] = []
var side := 0
## Menu use: the view closes itself on Esc (in a match game.gd does).
var standalone := false

var graph: Dictionary = {}
var states: Dictionary = {}
var focus := ""
var zoom: float:
	get:
		return _pz.zoom if _pz != null else 1.0
var _views: Dictionary = {}
var _path: Array = []
var _matched: Dictionary = {}
var _folded: Dictionary = {}
var _hidden: Dictionary = {}
var _lanes: Dictionary = {}
var _extent := Vector2.ONE
var _body: Control
var _content: Control
var _canvas: EdgeCanvas
var _overview: OverviewMap
var _legend: Legend
var _picker: OptionButton
var _search: LineEdit
var _portraits: PortraitCache
var _pz: PanZoom
var _timer: Timer
var _input_handler: Node


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = Style.menu_theme()
	visible = false
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.6)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	for s: String in ["left", "top", "right", "bottom"]:
		panel.set("offset_" + s, 24.0 * (1 if s in ["left", "top"] else -1))
	add_child(panel)
	var col := VBoxContainer.new()
	panel.add_child(col)
	col.add_child(_header())
	_body = Control.new()
	_body.clip_contents = true
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.mouse_filter = Control.MOUSE_FILTER_STOP
	_input_handler = MapInput.new()
	_input_handler.view = self
	add_child(_input_handler)
	_body.gui_input.connect(_input_handler.body_input)
	_body.resized.connect(_sync_overview)
	col.add_child(_body)
	_content = Control.new()
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(_content)
	_canvas = EdgeCanvas.new()
	_content.add_child(_canvas)
	_overview = OverviewMap.new()
	_overview.custom_minimum_size = Vector2(230, 130)
	_overview.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_overview.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_overview.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 10)
	_overview.jump.connect(func(p: Vector2) -> void: _pz.center_on(p))
	_body.add_child(_overview)
	_legend = Legend.new()
	col.add_child(_legend)
	_pz = PanZoom.new()
	_pz.body = _body
	_pz.content = _content
	_pz.changed.connect(_on_view_changed)
	add_child(_pz)
	_portraits = PortraitCache.new()
	add_child(_portraits)
	_timer = Timer.new()
	_timer.wait_time = 1.0
	_timer.timeout.connect(refresh)
	add_child(_timer)


func _header() -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.add_child(Style.heading("Race Tech Map"))
	_picker = OptionButton.new()
	_picker.focus_mode = Control.FOCUS_NONE
	_picker.item_selected.connect(show_side)
	h.add_child(_picker)
	_search = LineEdit.new()
	_search.placeholder_text = "Search (Ctrl+F)..."
	_search.custom_minimum_size = Vector2(220, 0)
	_search.clear_button_enabled = true
	_search.text_changed.connect(_on_search)
	_search.text_submitted.connect(func(_t: String) -> void: _jump_to_match())
	h.add_child(_search)
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(Style.button("Expand all", _unfold_all, false, "Show every folded branch"))
	h.add_child(Style.button("Fit", fit, false, "Fit the whole tree in view (Home)"))
	h.add_child(Style.button("Close", close_panel, false, "Close (Shift+T or Esc)"))
	for b in h.get_children():
		if b is Button and not b is OptionButton:
			(b as Button).custom_minimum_size = Vector2(0, 40)
			(b as Button).focus_mode = Control.FOCUS_NONE
	return h


func is_open() -> bool:
	return visible


func open() -> void:
	visible = true
	if _picker.item_count != sides.size():
		_picker.clear()
		for s: Dictionary in sides:
			_picker.add_item(s["name"])
	if graph.is_empty() and not sides.is_empty():
		_picker.select(side)
		show_side(side)
	refresh()
	_fit_instant.call_deferred()
	if world != null:
		_timer.start()


func toggle() -> void:
	if visible:
		close_panel()
	else:
		open()


func close_panel() -> void:
	visible = false
	_timer.stop()
	closed.emit()


func show_side(i: int) -> void:
	side = clampi(i, 0, sides.size() - 1)
	var s: Dictionary = sides[side]
	graph = GraphModel.build(data, s["faction"], s["species"], Sources.load_upgrades())
	focus = ""
	_path = []
	_folded.clear()
	_hidden.clear()
	_rebuild()
	refresh()
	_fit_instant.call_deferred()


func refresh() -> void:
	if graph.is_empty():
		return
	var s: Dictionary = sides[side]
	var live: bool = world != null and str(world.species_of(local_player)) == s["species"]
	states = LiveState.compute(world, local_player, graph) if live else LiveState.static_states(graph)
	var dim_out := not _path.is_empty()
	for id: String in _views:
		var v: NodeView = _views[id]
		v.visible = not _hidden.has(id)
		v.folded = _folded.has(id)
		v.set_state(states[id], _path.has(id), id == focus, _matched.is_empty() or _matched.has(id),
			dim_out and not _path.has(id))
		v.tooltip_body = TooltipText.build(graph, id, states[id])
	_canvas.path = _path
	_canvas.folded_away = _hidden
	_canvas.faded = {} if _matched.is_empty() else _unmatched()
	_canvas.queue_redraw()
	_sync_overview()


func _rebuild() -> void:
	MapBuilder.build(self)


## Click a node: light the way from the worker to it (click again: clear).
func select(id: String) -> void:
	focus = "" if focus == id else id
	_path = [] if focus.is_empty() else GraphModel.path_to(graph, focus)
	refresh()


func _toggle_fold(id: String) -> void:
	if _folded.has(id):
		_folded.erase(id)
	else:
		_folded[id] = true
	_hidden = Fold.hidden(graph, _folded)
	refresh()


func _unfold_all() -> void:
	_folded.clear()
	_hidden.clear()
	refresh()


func _on_hover(id: String, on: bool) -> void:
	_canvas.hover = id if on else ("" if _canvas.hover == id else _canvas.hover)
	_canvas.queue_redraw()


func _on_search(text: String) -> void:
	_matched.clear()
	var q := text.strip_edges().to_lower()
	if not q.is_empty():
		for id: String in graph["nodes"]:
			if str(graph["nodes"][id]["name"]).to_lower().contains(q) or id.contains(q):
				_matched[id] = true
		if _matched.is_empty():
			_matched["__none__"] = true
	refresh()


func _jump_to_match() -> void:
	var ids := _matched.keys().filter(func(k: String) -> bool: return _views.has(k))
	if ids.is_empty():
		return
	ids.sort()
	if focus != ids[0]:
		select(ids[0])
	_pz.center_on((_views[ids[0]] as NodeView).position + NodeView.SIZE / 2.0)


func _unmatched() -> Dictionary:
	var out := {}
	for id: String in graph["nodes"]:
		if not _matched.has(id):
			out[id] = true
	return out


func fit() -> void:
	_pz.fit(_extent)


func _fit_instant() -> void:
	_pz.fit(_extent, true)


func _on_view_changed() -> void:
	_canvas.zoom = _pz.zoom
	_sync_overview()


func _sync_overview() -> void:
	if _overview == null or _pz == null or _content == null:
		return
	var blocks: Array = []
	for id: String in _views:
		if not _hidden.has(id):
			var v: NodeView = _views[id]
			blocks.append({"rect": Rect2(v.position, NodeView.SIZE), "color": v.role_color, "path": _path.has(id)})
	_overview.blocks = blocks
	_overview.view = _pz.view_rect()
	_overview.queue_redraw()
