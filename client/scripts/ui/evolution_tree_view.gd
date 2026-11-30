## The Evolution Tree screen (T, or Tree on the Evolve page): the faction's
## units as nodes by tier, arrows labelled with building and cost, node
## states (owned count, being made, available, locked with the reason),
## each building's traits and elements (forks), set bonuses, the super form
## at the end and the elemental ring. Hover a node for its stats and why it
## is locked; click it to light the path from the selected unit.
## Everything it shows comes from EvolutionLogic.tree_model (pure, tested
## headless); this node only lays it out (layout() is static too) and draws.
extends "res://scripts/ui/evolution_tree_view/tree_view_draw.gd"


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	if ResourceLoader.exists(ICON_LIBRARY):
		_icon_lib = load(ICON_LIBRARY)
	var close := Button.new()
	close.name = "Close"
	close.text = "  Close (T)  "
	close.focus_mode = Control.FOCUS_NONE
	close.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	close.position = Vector2(-140, 16)
	close.pressed.connect(close_panel)
	add_child(close)


func is_open() -> bool:
	return visible


func toggle() -> void:
	if visible:
		close_panel()
	else:
		open_panel()


func open_panel() -> void:
	refresh()
	visible = true


func close_panel() -> void:
	visible = false
	focus_unit = ""


func refresh() -> void:
	if world == null:
		return
	model = EvolutionLogic.tree_model(world, local_player, species, selection, focus_unit)
	_rects = layout(model, size if size.x > 0 else Vector2(1600, 900))
	queue_redraw()


func _process(_delta: float) -> void:
	# Counts and states follow the game while open (cheap: one model a second).
	if visible and Engine.get_process_frames() % 30 == 0:
		refresh()


## Node rectangles for a tree model: {unit_id: Rect2, "__super": Rect2}.
## Rows top to bottom, each row centred in the tree area left of the side panel.
static func layout(m: Dictionary, area: Vector2) -> Dictionary:
	var out := {}
	if m.is_empty():
		return out
	var tree_w := area.x - SIDE_WIDTH - MARGIN.x * 2
	var rows: Array = m["rows"]
	for r in rows.size():
		var row: Array = rows[r]
		var total := row.size() * NODE_SIZE.x + (row.size() - 1) * GAP.x
		var x0 := MARGIN.x + (tree_w - total) / 2.0
		for i in row.size():
			out[row[i]] = Rect2(Vector2(x0 + i * (NODE_SIZE.x + GAP.x), MARGIN.y + r * (NODE_SIZE.y + GAP.y)), NODE_SIZE)
	if not (m["super"] as Dictionary).is_empty():
		out["__super"] = Rect2(Vector2(MARGIN.x + (tree_w - NODE_SIZE.x * 1.4) / 2.0,
			MARGIN.y + rows.size() * (NODE_SIZE.y + GAP.y)), NODE_SIZE * Vector2(1.4, 1.2))
	return out


## Unit id (or "__super") under a point, or "".
func node_at(p: Vector2) -> String:
	for id: String in _rects:
		if (_rects[id] as Rect2).has_point(p):
			return id
	return ""


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var id := node_at(event.position)
		focus_unit = "" if id == focus_unit or id == "__super" else id
		refresh()
		accept_event()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		close_panel()
		accept_event()


func _get_tooltip(at: Vector2) -> String:
	var id := node_at(at)
	if id.is_empty():
		return ""
	if id == "__super":
		var s: Dictionary = model["super"]
		return "%s: %s\nAscend at the %s after visiting every mutation building%s.\nLimit %d (you have %d)." % [
			s["name"], s["unit_name"], world.data.buildings[s["building"]].name,
			(" and holding " + ", ".join(s["requires"])) if not (s["requires"] as Array).is_empty() else "",
			s["cap"], s["owned"]]
	var n: Dictionary = model["nodes"][id]
	var lines: Array[String] = [n["name"], n["stats"]]
	var ud: GameData.UnitDef = world.data.units[id]
	if not ud.description.is_empty():
		lines.append(ud.description)
	if n["owned"] > 0:
		lines.append("You have %d." % n["owned"])
	if n["in_production"] > 0:
		lines.append("%d on the way." % n["in_production"])
	if n["state"] == "locked" and not String(n["why"]).is_empty():
		lines.append("Locked: " + n["why"])
	lines.append("Click to show the path from your selection.")
	return "\n".join(lines)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BG)
	if model.is_empty():
		return
	var font := get_theme_default_font()
	draw_string(font, Vector2(MARGIN.x, 36), "Evolution Tree", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, TEXT)
	if not String(model["progress_text"]).is_empty():
		draw_string(font, Vector2(MARGIN.x + 220, 36), model["progress_text"], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, PATH)
	for e: Dictionary in model["edges"]:
		_draw_edge(font, e)
	for id: String in model["nodes"]:
		_draw_node(font, id, model["nodes"][id])
	if _rects.has("__super"):
		_draw_super(font)
	_draw_side(font)
