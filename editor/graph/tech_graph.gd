## Mutation / tech graph: unit -> [building] -> unit for one faction.
##
## Unit nodes are the units; each mutation is a node titled by the building it
## happens in, with its cost and time editable in place. Drag from a unit's
## right port to another unit's left port to create a mutation; drag between
## a unit and a mutation to re-point it. All edits are DataRepo records in the
## shared data history, so Ctrl+Z works here and in the data editor alike.
## Node positions are editor-only and live in the user folder, not in data/.
extends VBoxContainer

signal status(text: String)
signal title_changed
signal open_record(data_type: String, id: String)

const ETheme = preload("res://editor/ui/editor_theme.gd")
const Icons = preload("res://editor/ui/icons.gd")
const W = preload("res://editor/ui/widgets.gd")
const Balance = preload("res://editor/core/balance.gd")
const JsonIO = preload("res://editor/core/json_io.gd")
const Paths = preload("res://editor/core/paths.gd")
## The game's tree layout (rows = mutation depth, columns by parents), so the
## editor and the in-game Evolution Tree arrange a faction the same way.
const EvolutionTree = preload("res://sim/evolution_tree.gd")

const COL_W := 300.0
const ROW_H := 150.0
const UNIT_COLOR := Color("#3b6ea8")
const MUT_COLOR := Color("#9c6d22")

var repo
var history
var faction := ""

var _graph: GraphEdit
var _faction_pick: OptionButton
var _layout: Dictionary = {}
var _rebuilding := false
var _built := false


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


# --- Building the graph ---

func refresh() -> void:
	if not _built or not visible and _graph.get_child_count() > 0:
		return
	_rebuilding = true
	var scroll := _graph.scroll_offset
	var zoom := _graph.zoom
	_graph.clear_connections()
	for c in _graph.get_children():
		if c is GraphNode:
			_graph.remove_child(c)
			c.queue_free()
	var units := _faction_units()
	var muts := _faction_mutations(units)
	var pos := _positions(units, muts)
	for uid: String in units:
		_graph.add_child(_unit_node(uid, pos.get("u:" + uid, Vector2.ZERO)))
	for mid: String in muts:
		_graph.add_child(_mutation_node(mid, pos.get("m:" + mid, Vector2.ZERO)))
	for mid: String in muts:
		var m: Dictionary = repo.get_data("mutation", mid)
		if units.has(m.get("from_unit")):
			_graph.connect_node("u_" + str(m["from_unit"]), 0, "m_" + mid, 0)
		if units.has(m.get("to_unit")):
			_graph.connect_node("m_" + mid, 0, "u_" + str(m["to_unit"]), 0)
	_rebuilding = false
	if _layout.has(faction) and _layout[faction].has("_view"):
		_graph.zoom = zoom
		_graph.scroll_offset = scroll
	else:
		_fit.call_deferred()


func _faction_units() -> Array[String]:
	var out: Array[String] = []
	for uid: String in repo.ids("unit"):
		if repo.get_data("unit", uid).get("faction") == faction:
			out.append(uid)
	return out


func _faction_mutations(units: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for mid: String in repo.ids("mutation"):
		var m: Dictionary = repo.get_data("mutation", mid)
		if units.has(m.get("from_unit")) or units.has(m.get("to_unit")) \
				or repo.get_data("building", str(m.get("building", ""))).get("faction") == faction:
			out.append(mid)
	return out


## Saved positions where known; otherwise EvolutionTree.rows_for, the
## layout the in-game tree uses, turned sideways: depth runs left to right
## (a unit column, then its mutations' column), siblings top to bottom.
## Any unit may be a source, so units nothing mutates into are roots.
func _positions(units: Array[String], muts: Array[String]) -> Dictionary:
	var saved: Dictionary = _layout.get(faction, {})
	var edges: Array = []
	var has_parent := {}
	for mid in muts:
		var m: Dictionary = repo.get_data("mutation", mid)
		if units.has(m.get("from_unit")) and units.has(m.get("to_unit")):
			edges.append({"from": str(m["from_unit"]), "to": str(m["to_unit"])})
			has_parent[str(m["to_unit"])] = true
	var roots: Array = []
	for uid in units:
		if not has_parent.has(uid):
			roots.append(uid)
	var lay := EvolutionTree.rows_for(roots, edges)
	var depth := {}
	var out := {}
	for uid in units:
		var n: Dictionary = lay["nodes"].get(uid, {"row": 0, "col": 0})
		depth[uid] = n["row"]
		out["u:" + uid] = Vector2(int(n["row"]) * 2 * COL_W, int(n["col"]) * ROW_H)
	var mut_rows := {}
	for mid in muts:
		var m: Dictionary = repo.get_data("mutation", mid)
		var from_d: int = depth.get(m.get("from_unit"), 0)
		var col := from_d * 2 + 1
		var row: int = mut_rows.get(col, 0)
		mut_rows[col] = row + 1
		var target: Vector2 = out.get("u:" + str(m.get("to_unit", "")), Vector2(0, row * ROW_H))
		out["m:" + mid] = Vector2(col * COL_W, target.y + 10)
	# Keep mutation nodes in a column from overlapping.
	var by_col := {}
	for k: String in out:
		if k.begins_with("m:"):
			by_col.get_or_add(out[k].x, []).append(k)
	for x: float in by_col:
		var keys: Array = by_col[x]
		keys.sort_custom(func(a: String, b: String) -> bool: return out[a].y < out[b].y)
		var y := -INF
		for k: String in keys:
			if out[k].y < y + ROW_H * 1.25:
				out[k].y = y + ROW_H * 1.25
			y = out[k].y
	for k: String in saved:
		if out.has(k):
			out[k] = Vector2(saved[k][0], saved[k][1])
	return out


func _unit_node(uid: String, at: Vector2) -> GraphNode:
	var d: Dictionary = repo.get_data("unit", uid)
	var g := GraphNode.new()
	g.name = "u_" + uid
	g.title = str(d.get("name", uid))
	g.position_offset = at
	g.custom_minimum_size = Vector2(200, 0)
	g.tooltip_text = "%s\nDouble-click to open in the data editor" % uid
	_style_node(g, UNIT_COLOR)
	var m := Balance.unit_metrics(repo, uid)
	var info := Label.new()
	var tags: Array = d.get("tags", [])
	info.text = "Tier %d%s" % [int(d.get("tier", 1)), "  ·  worker" if tags.has("worker") else ("  ·  capital" if tags.has("capital") else "")]
	info.add_theme_color_override("font_color", ETheme.TEXT_DIM)
	info.add_theme_font_size_override("font_size", 12)
	g.add_child(info)
	var stats := Label.new()
	stats.text = "%d HP   %s DPS" % [int(d.get("hp", 0)), Balance.fmt(m["dps"])]
	g.add_child(stats)
	var cost := Label.new()
	cost.text = "Real cost  %d food · %d min" % [int(m["cost"].get("food", 0)), int(m["cost"].get("minerals", 0))]
	cost.add_theme_color_override("font_color", ETheme.ACCENT)
	cost.add_theme_font_size_override("font_size", 12)
	g.add_child(cost)
	var trained := _trained_at(uid)
	if not trained.is_empty():
		var t := Label.new()
		t.text = "Trained at %s" % trained
		t.add_theme_color_override("font_color", ETheme.TEXT_DIM)
		t.add_theme_font_size_override("font_size", 11)
		g.add_child(t)
	g.set_slot(0, true, 0, Color("#8fb8e8"), true, 0, Color("#8fb8e8"))
	g.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.double_click:
			open_record.emit("unit", uid))
	return g


func _trained_at(uid: String) -> String:
	for bid: String in repo.ids("building"):
		var b: Dictionary = repo.get_data("building", bid)
		if (b.get("produces", []) as Array).has(uid):
			return str(b.get("name", bid))
	return ""


func _mutation_node(mid: String, at: Vector2) -> GraphNode:
	var m: Dictionary = repo.get_data("mutation", mid)
	var g := GraphNode.new()
	g.name = "m_" + mid
	var bname := str(repo.get_data("building", str(m.get("building", ""))).get("name", m.get("building", "?")))
	g.title = bname
	g.position_offset = at
	g.custom_minimum_size = Vector2(230, 0)
	g.tooltip_text = "%s\nMutation inside %s" % [mid, bname]
	_style_node(g, MUT_COLOR)
	var errs: Array = repo.validate_record("mutation", m)
	# Building picker: the "unit -> building -> unit" choice itself.
	var bids: Array[String] = []
	for bid: String in repo.ids("building"):
		if repo.get_data("building", bid).get("faction") in [faction, "neutral"]:
			bids.append(bid)
	var bopt := OptionButton.new()
	for bid in bids:
		bopt.add_item(str(repo.get_data("building", bid).get("name", bid)))
	bopt.select(maxi(bids.find(str(m.get("building", ""))), 0))
	bopt.tooltip_text = "Building the unit enters (a worker, or any fighter for chains)"
	bopt.item_selected.connect(func(i: int) -> void: _set_building(mid, bids[i]))
	bopt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var brow := HBoxContainer.new()
	var bl := Label.new()
	bl.text = "Building"
	bl.add_theme_color_override("font_color", ETheme.TEXT_DIM)
	bl.add_theme_font_size_override("font_size", 12)
	brow.add_child(bl)
	brow.add_child(bopt)
	g.add_child(brow)
	var row := HBoxContainer.new()
	row.add_child(_mini_spin("Food", m.get("cost", {}).get("food", 0), 5, func(v: float) -> void: _set_field(mid, ["cost", "food"], int(v))))
	row.add_child(_mini_spin("Min", m.get("cost", {}).get("minerals", 0), 5, func(v: float) -> void: _set_field(mid, ["cost", "minerals"], int(v))))
	g.add_child(row)
	var trow := HBoxContainer.new()
	trow.add_child(_mini_spin("Time", m.get("time", 1), 1, func(v: float) -> void: _set_field(mid, ["time"], v if v != floorf(v) or m.get("time") is float else int(v)), "s"))
	g.add_child(trow)
	if not errs.is_empty():
		var e := Label.new()
		e.text = errs[0]["message"]
		e.add_theme_color_override("font_color", ETheme.ERROR)
		e.add_theme_font_size_override("font_size", 11)
		e.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		e.custom_minimum_size.x = 200
		g.add_child(e)
	g.set_slot(0, true, 0, Color("#e8c07a"), true, 0, Color("#e8c07a"))
	g.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.double_click:
			open_record.emit("mutation", mid))
	return g


func _mini_spin(label: String, value: Variant, step: float, on_change: Callable, suffix: String = "") -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	var l := Label.new()
	l.text = label
	l.add_theme_color_override("font_color", ETheme.TEXT_DIM)
	l.add_theme_font_size_override("font_size", 12)
	h.add_child(l)
	var s := SpinBox.new()
	s.min_value = 0
	s.max_value = 100000
	s.allow_greater = true
	s.step = step
	s.value = float(value)
	s.suffix = suffix
	s.select_all_on_focus = true
	s.custom_minimum_size.x = 78
	s.value_changed.connect(on_change)
	h.add_child(s)
	return h


func _style_node(g: GraphNode, color: Color) -> void:
	var title := ETheme.box(color.darkened(0.25), 0, color, 1, 10, 5)
	title.corner_radius_top_left = 6
	title.corner_radius_top_right = 6
	var title_sel := ETheme.box(color, 0, ETheme.ACCENT, 2, 10, 5)
	title_sel.corner_radius_top_left = 6
	title_sel.corner_radius_top_right = 6
	g.add_theme_stylebox_override("titlebar", title)
	g.add_theme_stylebox_override("titlebar_selected", title_sel)
	var body := ETheme.box(Color("#262a30"), 0, color.darkened(0.2), 1, 12, 8)
	body.corner_radius_bottom_left = 6
	body.corner_radius_bottom_right = 6
	var body_sel := ETheme.box(Color("#2c3038"), 0, ETheme.ACCENT, 2, 12, 8)
	body_sel.corner_radius_bottom_left = 6
	body_sel.corner_radius_bottom_right = 6
	g.add_theme_stylebox_override("panel", body)
	g.add_theme_stylebox_override("panel_selected", body_sel)


func _fit() -> void:
	var rect := Rect2()
	var first := true
	for c in _graph.get_children():
		if c is GraphNode:
			var r := Rect2(c.position_offset, c.size)
			rect = r if first else rect.merge(r)
			first = false
	if first:
		return
	var avail := _graph.size - Vector2(40, 40)
	var z := clampf(minf(avail.x / maxf(rect.size.x, 1.0), avail.y / maxf(rect.size.y, 1.0)), 0.4, 1.0)
	_graph.zoom = z
	_graph.scroll_offset = rect.position * z - (_graph.size - rect.size * z) / 2.0


# --- Edits (shared data history) ---

func _commit(label: String, changes: Dictionary) -> void:
	var before := {}
	for key: String in changes:
		var parts := key.split("/")
		before[key] = repo.get_data(parts[0], parts[1]).duplicate(true)
	var apply := func(records: Dictionary) -> void:
		for key: String in records:
			var parts := key.split("/")
			repo.set_record(parts[0], parts[1], records[key])
		refresh()
		title_changed.emit()
	apply.call(changes)
	history.push(label, apply.bind(before), apply.bind(changes))


func _set_field(mid: String, path: Array, value: Variant) -> void:
	if _rebuilding:
		return
	var m: Dictionary = repo.get_data("mutation", mid).duplicate(true)
	var parent: Dictionary = m
	for i in path.size() - 1:
		parent = parent.get_or_add(path[i], {})
	if parent.get(path[-1]) == value:
		return
	parent[path[-1]] = value
	var old: Dictionary = repo.get_data("mutation", mid).duplicate(true)
	var apply := func(d: Dictionary) -> void:
		repo.set_record("mutation", mid, d)
		title_changed.emit()
	# Spin boxes keep focus: update the record without rebuilding the graph.
	apply.call(m)
	history.push("%s: %s" % [mid, ".".join(PackedStringArray(path))], func() -> void:
		apply.call(old)
		refresh(), func() -> void:
		apply.call(m)
		refresh(), "graph/%s/%s" % [mid, path])
	status.emit("%s %s = %s" % [mid, ".".join(PackedStringArray(path)), value])


## Moves a mutation to another building, keeping both buildings' mutates
## lists in step (validate.py checks that they agree).
func _set_building(mid: String, bid: String) -> void:
	if _rebuilding:
		return
	var m: Dictionary = repo.get_data("mutation", mid).duplicate(true)
	var old_bid := str(m.get("building", ""))
	if old_bid == bid:
		return
	m["building"] = bid
	var changes := {"mutation/%s" % mid: m}
	if repo.has("building", old_bid):
		var ob: Dictionary = repo.get_data("building", old_bid).duplicate(true)
		ob["mutates"] = (ob.get("mutates", []) as Array).filter(func(x: Variant) -> bool: return x != mid)
		changes["building/%s" % old_bid] = ob
	var nb: Dictionary = repo.get_data("building", bid).duplicate(true)
	if not (nb.get("mutates", []) as Array).has(mid):
		nb["mutates"] = (nb.get("mutates", []) as Array) + [mid]
	changes["building/%s" % bid] = nb
	_commit("Move %s to %s" % [mid, bid], changes)
	status.emit("%s now happens in %s" % [mid, nb.get("name", bid)])


func _on_connect(from: StringName, _from_port: int, to: StringName, _to_port: int) -> void:
	var a := str(from)
	var b := str(to)
	if a.begins_with("u_") and b.begins_with("m_"):
		var mid := b.substr(2)
		var m: Dictionary = repo.get_data("mutation", mid).duplicate(true)
		m["from_unit"] = a.substr(2)
		_commit("Set %s source" % mid, {"mutation/%s" % mid: m})
	elif a.begins_with("m_") and b.begins_with("u_"):
		var mid := a.substr(2)
		var m: Dictionary = repo.get_data("mutation", mid).duplicate(true)
		m["to_unit"] = b.substr(2)
		_commit("Set %s result" % mid, {"mutation/%s" % mid: m})
	elif a.begins_with("u_") and b.begins_with("u_"):
		_new_mutation(a.substr(2), b.substr(2))
	else:
		status.emit("Connect units to mutations: unit → mutation → unit")


func _new_mutation(src: String, dst: String) -> void:
	if src == dst:
		status.emit("A unit cannot mutate into itself")
		return
	# Prefer a building that already hosts mutations for this faction.
	var bid := ""
	for b: String in repo.ids("building"):
		var bd: Dictionary = repo.get_data("building", b)
		if bd.get("faction") == faction and not (bd.get("mutates", []) as Array).is_empty():
			bid = b
			break
	if bid.is_empty():
		for b: String in repo.ids("building"):
			if repo.get_data("building", b).get("faction") == faction:
				bid = b
				break
	var mid: String = repo.unique_id("mut_%s_to_%s" % [src, dst.trim_prefix(faction.trim_suffix("s") + "_")])
	var m := {"id": mid, "from_unit": src, "building": bid, "to_unit": dst, "cost": {"food": 25, "minerals": 25}, "time": 15}
	var changes := {"mutation/%s" % mid: m}
	if not bid.is_empty():
		var bd: Dictionary = repo.get_data("building", bid).duplicate(true)
		bd["mutates"] = (bd.get("mutates", []) as Array) + [mid]
		changes["building/%s" % bid] = bd
	var spos := Vector2.ZERO
	var dpos := Vector2.ZERO
	for c in _graph.get_children():
		if c.name == "u_" + src:
			spos = c.position_offset
		elif c.name == "u_" + dst:
			dpos = c.position_offset
	_layout.get_or_add(faction, {})["m:" + mid] = [(spos.x + dpos.x) / 2.0, (spos.y + dpos.y) / 2.0 + 40.0]
	_commit("New mutation %s" % mid, changes)
	status.emit("Created %s in %s. Pick the building and cost on the new node." % [mid, bid])


func _on_disconnect(from: StringName, _fp: int, to: StringName, _tp: int) -> void:
	status.emit("A mutation always needs a source and a result: drag a new link onto the port to re-point it, or select the mutation and press Del")


func _on_delete_nodes(nodes: Array[StringName]) -> void:
	var changes := {}
	var n := 0
	for name: StringName in nodes:
		var s := str(name)
		if not s.begins_with("m_"):
			status.emit("Units are deleted in the Data editor; here you remove mutations")
			continue
		var mid := s.substr(2)
		changes["mutation/%s" % mid] = {}
		n += 1
		for bid: String in repo.ids("building"):
			var key := "building/%s" % bid
			var bd: Dictionary = changes.get(key, repo.get_data("building", bid)).duplicate(true)
			if (bd.get("mutates", []) as Array).has(mid):
				bd["mutates"] = (bd["mutates"] as Array).filter(func(x: Variant) -> bool: return x != mid)
				changes[key] = bd
	if n > 0:
		_commit("Delete %d mutation(s)" % n, changes)
		status.emit("Deleted %d mutation(s). Ctrl+Z restores them." % n)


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
