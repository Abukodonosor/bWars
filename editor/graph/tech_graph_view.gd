## Graph building of tech_graph.gd (split out to keep files short): nodes,
## positions and fit. tech_graph.gd extends this.
extends "tech_graph_edits.gd"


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
