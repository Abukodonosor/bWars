## The Race Tech Map screen: a big centred panel with one race's whole tree
## left to right (Workers -> Buildings -> Mutation steps -> Soldiers ->
## Capital and Heroes), a picture on every node, labelled arrows, live states
## in a match (static in the menu), path highlight on click, search, a race
## and species switch, wheel zoom and middle-drag pan.
##
##   var v := TechMapView.new(); v.data = data; v.world = world (or null)
##   v.sides = TechMapView.sides_for(data, "ants"); add_child(v); v.open()
extends Control

signal closed

const GameData = preload("res://sim/game_data.gd")
const Fixed = preload("res://sim/fixed.gd")
const DataLoader = preload("res://sim/data_loader.gd")
const Style = preload("res://scripts/ui/menu_style.gd")
const GraphModel = preload("graph_model.gd")
const Layout = preload("layout.gd")
const LiveState = preload("live_state.gd")
const PortraitCache = preload("portrait_cache.gd")
const NodeView = preload("node_view.gd")
const EdgeCanvas = preload("edge_canvas.gd")
const TooltipText = preload("tooltip_text.gd")
const Legend = preload("legend.gd")

const CELL := Vector2(180, 150)
const MARGIN := Vector2(30, 40)
const ZOOM_MIN := 0.35
const ZOOM_MAX := 1.8
## Stage 1 races (bees are parked for stage 2).
const PARKED_FACTIONS: Array[String] = ["bees"]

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
var zoom := 1.0
var _views: Dictionary = {}
var _path: Array = []
var _matched: Dictionary = {}
var _body: Control
var _content: Control
var _canvas: EdgeCanvas
var _picker: OptionButton
var _search: LineEdit
var _portraits: PortraitCache
var _timer: Timer
var _dragging := false


## Playable sides of a faction ("" = every stage 1 race): its species, or
## the faction itself when it has none.
static func sides_for(d: GameData, faction := "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var fids := d.factions.keys()
	fids.sort()
	for f: String in fids:
		if (not faction.is_empty() and f != faction) or (faction.is_empty() and PARKED_FACTIONS.has(f)):
			continue
		var sp: Array = d.species.keys().filter(func(s: String) -> bool: return d.species[s] == f)
		sp.sort()
		if sp.is_empty():
			out.append({"faction": f, "species": "", "name": (d.factions[f] as GameData.FactionDef).name})
		for s: String in sp:
			out.append({"faction": f, "species": s, "name": s.capitalize()})
	return out


## data/upgrades/*.json when present, else [] (the model shows the planned set).
static func load_upgrades() -> Array:
	var out: Array = []
	var dir := DataLoader.default_data_dir().path_join("upgrades")
	if not DirAccess.dir_exists_absolute(dir):
		return out
	var files := Array(DirAccess.get_files_at(dir))
	files.sort()
	for f: String in files:
		if f.ends_with(".json"):
			var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join(f)))
			if d is Dictionary:
				out.append(d)
	return out


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = Style.menu_theme()
	visible = false
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.55)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	for s: String in ["left", "top", "right", "bottom"]:
		panel.set("offset_" + s, 40.0 * (1 if s in ["left", "top"] else -1))
	add_child(panel)
	var col := VBoxContainer.new()
	panel.add_child(col)
	col.add_child(_header())
	_body = Control.new()
	_body.clip_contents = true
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.mouse_filter = Control.MOUSE_FILTER_STOP
	_body.gui_input.connect(_body_input)
	col.add_child(_body)
	_content = Control.new()
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(_content)
	_canvas = EdgeCanvas.new()
	_content.add_child(_canvas)
	col.add_child(Legend.new())
	_portraits = PortraitCache.new()
	add_child(_portraits)
	_timer = Timer.new()
	_timer.wait_time = 1.0
	_timer.timeout.connect(refresh)
	add_child(_timer)


func _header() -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	var t := Style.heading("Race Tech Map")
	h.add_child(t)
	_picker = OptionButton.new()
	_picker.focus_mode = Control.FOCUS_NONE
	_picker.item_selected.connect(show_side)
	h.add_child(_picker)
	_search = LineEdit.new()
	_search.placeholder_text = "Search units, buildings..."
	_search.custom_minimum_size = Vector2(260, 0)
	_search.text_changed.connect(_on_search)
	_search.text_submitted.connect(func(_t: String) -> void: _jump_to_match())
	h.add_child(_search)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(gap)
	h.add_child(Style.button("Fit", fit, false, "Fit the whole tree in view"))
	h.add_child(Style.button("Close", close_panel, false, "Close (T or Esc)"))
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
	graph = GraphModel.build(data, s["faction"], s["species"], load_upgrades())
	focus = ""
	_path = []
	_rebuild()
	refresh()
	fit.call_deferred()


func refresh() -> void:
	if graph.is_empty():
		return
	var s: Dictionary = sides[side]
	var live: bool = world != null and str(world.species_of(local_player)) == s["species"]
	states = LiveState.compute(world, local_player, graph) if live else LiveState.static_states(graph)
	for id: String in _views:
		var v: NodeView = _views[id]
		v.set_state(states[id], _path.has(id), id == focus, _matched.is_empty() or _matched.has(id))
		v.tooltip_body = TooltipText.build(graph, id, states[id])
	_canvas.path = _path
	_canvas.faded = {} if _matched.is_empty() else _unmatched()
	_canvas.queue_redraw()


func _rebuild() -> void:
	for v: Node in _views.values():
		v.queue_free()
	_views.clear()
	var lay := Layout.compute(graph)
	var rects := {}
	var sp: String = sides[side]["species"]
	for id: String in lay["pos"]:
		var n: Dictionary = graph["nodes"][id]
		var v := NodeView.new()
		var cb := func(t: Texture2D) -> void:
			if is_instance_valid(v):
				v.set_picture(t)
		v.setup(n, _portraits.request(_model_id(n), n["kind"], _radius(id), sp, cb))
		v.position = MARGIN + (lay["pos"][id] as Vector2) * CELL
		v.picked.connect(select)
		_content.add_child(v)
		_views[id] = v
		rects[id] = Rect2(v.position, NodeView.SIZE)
	_canvas.edges = graph["edges"]
	_canvas.rects = rects
	var extent := MARGIN * 2 + Vector2(lay["cols"], lay["rows"]) * CELL
	_content.size = extent
	_canvas.size = extent


## Steps and upgrades show their building's model (the place it happens).
func _model_id(n: Dictionary) -> String:
	return str(n.get("building", n["id"])) if n["kind"] in ["step", "upgrade"] else n["id"]


func _radius(id: String) -> float:
	if data.units.has(id):
		return float((data.units[id] as GameData.UnitDef).radius) / Fixed.SCALE
	if data.buildings.has(id):
		return float((data.buildings[id] as GameData.BuildingDef).radius) / Fixed.SCALE
	return 1.0


## Click a node: light the way from the worker to it (click again: clear).
func select(id: String) -> void:
	focus = "" if focus == id else id
	_path = [] if focus.is_empty() else GraphModel.path_to(graph, focus)
	refresh()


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
	select(ids[0])
	var v: NodeView = _views[ids[0]]
	_content.position = _body.size / 2.0 - (v.position + NodeView.SIZE / 2.0) * zoom


func _unmatched() -> Dictionary:
	var out := {}
	for id: String in graph["nodes"]:
		if not _matched.has(id):
			out[id] = true
	return out


func fit() -> void:
	if _body.size.x <= 0 or _content.size.x <= 0:
		return
	var z := minf(_body.size.x / _content.size.x, _body.size.y / _content.size.y)
	_set_zoom(clampf(z, ZOOM_MIN, ZOOM_MAX), Vector2.ZERO)
	_content.position = (_body.size - _content.size * zoom) / 2.0


func _set_zoom(z: float, pivot: Vector2) -> void:
	var before := (pivot - _content.position) / zoom
	zoom = z
	_content.scale = Vector2(z, z)
	_content.position = pivot - before * z
	_canvas.zoom = z
	_canvas.queue_redraw()


func _body_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_set_zoom(minf(ZOOM_MAX, zoom * 1.12), mb.position)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_set_zoom(maxf(ZOOM_MIN, zoom / 1.12), mb.position)
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and not focus.is_empty():
			select(focus)
		_body.accept_event()
	elif e is InputEventMouseMotion and _dragging:
		_content.position += (e as InputEventMouseMotion).relative
		_body.accept_event()


func _unhandled_key_input(e: InputEvent) -> void:
	if standalone and visible and e is InputEventKey and e.pressed and (e as InputEventKey).keycode == KEY_ESCAPE:
		close_panel()
		get_viewport().set_input_as_handled()
