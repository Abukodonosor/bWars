## Compound field editors of schema_form.gd (split out to keep files short):
## id references, tags, costs and ability effects. schema_form.gd extends this.
extends "schema_form_base.gd"


## Which data types a field's ids point at (from DataRepo.REFS).
func _ref_types(path: Array) -> Array:
	if path.size() != 1:
		return []
	return repo.REFS.get(data_type, {}).get(path[0], [])


func _ref_candidates(types: Array) -> Array[String]:
	var out: Array[String] = []
	for t: String in types:
		out.append_array(repo.ids(t))
	if types.has("faction"):
		out.append("neutral")
	return out


func _display(id: String, types: Array) -> String:
	for t: String in types:
		var d: Dictionary = repo.get_data(t, id)
		if not d.is_empty():
			return "%s" % d.get("name", id)
	return id


func _ref_picker(path: Array, value: Variant, types: Array) -> OptionButton:
	var o := OptionButton.new()
	var ids := _ref_candidates(types)
	for id in ids:
		o.add_item(_display(id, types) if _display(id, types) != id else id)
		o.set_item_tooltip(o.item_count - 1, id)
	var i := ids.find(str(value))
	if i < 0:
		o.add_item("%s (missing)" % value if value != null and str(value) != "" else "(choose)")
		i = o.item_count - 1
	o.select(i)
	o.tooltip_text = str(value)
	o.item_selected.connect(func(idx: int) -> void:
		if idx < ids.size():
			_emit(path, ids[idx]))
	return o


## Chips for an id list with a picker to add more. Order is kept; for hero
## abilities the ultimate stays last as the schema notes require.
func _ref_list(path: Array, value: Variant, types: Array, schema: Dictionary) -> Control:
	var cur: Array = value if value is Array else []
	var v := VBoxContainer.new()
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 4)
	flow.add_theme_constant_override("v_separation", 4)
	v.add_child(flow)
	for i in cur.size():
		flow.add_child(_chip(_display(str(cur[i]), types), str(cur[i]), func() -> void:
			var next := cur.duplicate()
			next.remove_at(i)
			_emit(path, next)))
	var max_items := int(schema.get("maxItems", 1 << 20))
	if cur.size() < max_items:
		var add := MenuButton.new()
		add.text = "Add"
		add.icon = Icons.get_icon("add", 14, ETheme.ACCENT)
		add.flat = true
		var ids := _ref_candidates(types).filter(func(id: String) -> bool: return not cur.has(id))
		# Keep the list relevant: same faction first, then everything else.
		var fac := str(data.get("faction", ""))
		ids.sort_custom(func(a: String, b: String) -> bool:
			var fa := _faction_of(a, types) == fac
			var fb := _faction_of(b, types) == fac
			return fa and not fb or (fa == fb and a < b))
		for id: String in ids:
			add.get_popup().add_item("%s   (%s)" % [_display(id, types), id])
		add.get_popup().index_pressed.connect(func(idx: int) -> void:
			var next := cur.duplicate()
			next.append(ids[idx])
			_emit(path, next))
		flow.add_child(add)
	return v


func _faction_of(id: String, types: Array) -> String:
	for t: String in types:
		if repo.has(t, id):
			return repo.faction_of(t, id)
	return ""


func _tag_list(path: Array, value: Variant) -> Control:
	var cur: Array = value if value is Array else []
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 4)
	flow.add_theme_constant_override("v_separation", 4)
	for i in cur.size():
		flow.add_child(_chip(str(cur[i]), "", func() -> void:
			var next := cur.duplicate()
			next.remove_at(i)
			_emit(path, next)))
	var le := LineEdit.new()
	le.placeholder_text = "+ tag"
	le.custom_minimum_size.x = 80
	le.text_submitted.connect(func(t: String) -> void:
		var tag := t.strip_edges().to_lower().replace(" ", "_")
		if not tag.is_empty() and not cur.has(tag):
			var next := cur.duplicate()
			next.append(tag)
			_emit(path, next))
	flow.add_child(le)
	return flow


func _chip(text: String, tip: String, on_remove: Callable) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", ETheme.box(Color("#33373e"), 10, Color("#454b54"), 1, 8, 2))
	p.tooltip_text = tip
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 2)
	p.add_child(h)
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 12)
	h.add_child(l)
	var x := Button.new()
	x.flat = true
	x.icon = Icons.get_icon("close", 10, ETheme.TEXT_DIM)
	x.focus_mode = Control.FOCUS_NONE
	x.tooltip_text = "Remove"
	x.add_theme_stylebox_override("normal", ETheme.box(Color.TRANSPARENT, 8, Color.TRANSPARENT, 0, 2, 0))
	x.add_theme_stylebox_override("hover", ETheme.box(Color(1, 1, 1, 0.1), 8, Color.TRANSPARENT, 0, 2, 0))
	x.pressed.connect(on_remove)
	h.add_child(x)
	return p


## Resource cost as rows: food and minerals always, special resources on demand.
func _cost_editor(path: Array, value: Variant) -> Control:
	var cur: Dictionary = value if value is Dictionary else {}
	var v := VBoxContainer.new()
	var keys: Array = ["food", "minerals"]
	for k: Variant in cur:
		if not keys.has(k):
			keys.append(k)
	var grid := HFlowContainer.new()
	grid.add_theme_constant_override("h_separation", 10)
	v.add_child(grid)
	for k: String in keys:
		var pair := HBoxContainer.new()
		var l := Label.new()
		l.text = k.capitalize()
		l.add_theme_color_override("font_color", ETheme.TEXT_DIM)
		pair.add_child(l)
		var s := SpinBox.new()
		s.min_value = 0
		s.max_value = 100000
		s.step = 5
		s.custom_arrow_step = 5
		s.rounded = true
		s.allow_greater = true
		s.value = float(cur.get(k, 0))
		s.select_all_on_focus = true
		s.custom_minimum_size.x = 110
		s.value_changed.connect(func(x: float) -> void: _emit(path + [k], int(x), true))
		pair.add_child(s)
		grid.add_child(pair)
	var add := LineEdit.new()
	add.placeholder_text = "+ special resource"
	add.tooltip_text = "Add a faction-specific resource such as silk or nectar"
	add.custom_minimum_size.x = 150
	add.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	add.text_submitted.connect(func(t: String) -> void:
		var k := t.strip_edges().to_lower().replace(" ", "_")
		if not k.is_empty() and not cur.has(k):
			_emit(path + [k], 0))
	grid.add_child(add)
	return v


## Ability effects: each a card with its type and free-form scalar parameters.
func _effects_editor(parent: Control, path: Array, value: Variant) -> void:
	var cur: Array = value if value is Array else []
	var wrap := VBoxContainer.new()
	var title := Label.new()
	title.text = "Effects"
	title.add_theme_color_override("font_color", ETheme.ACCENT)
	wrap.add_child(title)
	for i in cur.size():
		var eff: Dictionary = cur[i] if cur[i] is Dictionary else {}
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", ETheme.box(Color("#1f2226"), 5, ETheme.BORDER, 1, 10, 8))
		var v := VBoxContainer.new()
		card.add_child(v)
		var head := HBoxContainer.new()
		var tl := LineEdit.new()
		tl.text = str(eff.get("type", ""))
		tl.placeholder_text = "effect type, e.g. damage"
		tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tl.text_submitted.connect(func(t: String) -> void: _emit(path + [i, "type"], t.strip_edges()))
		tl.focus_exited.connect(func() -> void:
			if tl.text.strip_edges() != str(eff.get("type", "")):
				_emit(path + [i, "type"], tl.text.strip_edges()))
		head.add_child(tl)
		var rm := W.icon_button("delete", "Remove effect")
		rm.pressed.connect(func() -> void:
			var next := cur.duplicate(true)
			next.remove_at(i)
			_emit(path, next))
		head.add_child(rm)
		v.add_child(head)
		for k: String in eff:
			if k == "type":
				continue
			var val: Variant = eff[k]
			var ctl: Control
			if val is bool:
				var cb := CheckBox.new()
				cb.button_pressed = val
				cb.toggled.connect(func(on: bool) -> void: _emit(path + [i, k], on))
				ctl = cb
			elif val is int or val is float:
				var s := SpinBox.new()
				s.min_value = -100000
				s.allow_greater = true
				s.max_value = 100000
				s.step = 1.0 if val is int else 0.05
				s.rounded = val is int
				s.value = float(val)
				s.select_all_on_focus = true
				var is_int: bool = val is int
				s.value_changed.connect(func(x: float) -> void: _emit(path + [i, k], int(x) if is_int else _tidy_float(x), true))
				ctl = s
			else:
				var le := LineEdit.new()
				le.text = str(val)
				le.text_submitted.connect(func(t: String) -> void: _emit(path + [i, k], t))
				ctl = le
			var row := W.row(v, k.replace("_", " "), ctl, "", 110)
			var x := W.icon_button("close", "Remove parameter")
			x.flat = true
			x.icon = Icons.get_icon("close", 12, ETheme.TEXT_DIM)
			x.custom_minimum_size = Vector2(24, 24)
			x.pressed.connect(func() -> void: _emit(path + [i, k], null))
			row.add_child(x)
		var add := LineEdit.new()
		add.placeholder_text = "+ parameter  (name=value)"
		add.text_submitted.connect(func(t: String) -> void:
			var parts := t.split("=", true, 1)
			var k := parts[0].strip_edges().to_lower().replace(" ", "_")
			if k.is_empty() or k == "type":
				return
			var raw := parts[1].strip_edges() if parts.size() > 1 else "0"
			var parsed: Variant = raw
			if raw.is_valid_int():
				parsed = raw.to_int()
			elif raw.is_valid_float():
				parsed = raw.to_float()
			elif raw in ["true", "false"]:
				parsed = raw == "true"
			_emit(path + [i, k], parsed))
		v.add_child(add)
		wrap.add_child(card)
	var add_eff := Button.new()
	add_eff.text = "Add effect"
	add_eff.icon = Icons.get_icon("add", 14, ETheme.ACCENT)
	add_eff.pressed.connect(func() -> void:
		var next := cur.duplicate(true)
		next.append({"type": "damage", "amount": 50})
		_emit(path, next))
	wrap.add_child(add_eff)
	_attach_errors(wrap, path, null)
	parent.add_child(wrap)
