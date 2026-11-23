## A form generated from a JSON schema: one editor per property, nested
## objects as sub-sections, id references as pickers, errors shown under the
## field they belong to.
##
## The form never mutates the record it shows. Every edit builds a changed
## copy and emits `edited`; the data editor applies it to the DataRepo and
## records the undo step, then calls show_record() again.
extends VBoxContainer

## new_data: the full changed record. merge_key groups keystrokes into one undo step.
signal edited(new_data: Dictionary, label: String, merge_key: String)
## Rename requested for the record's id field.
signal rename_requested(new_id: String)

const ETheme = preload("res://editor/ui/editor_theme.gd")
const Icons = preload("res://editor/ui/icons.gd")
const W = preload("res://editor/ui/widgets.gd")
const JsonSchema = preload("res://editor/core/json_schema.gd")

## Fields that read better as a big text box.
const MULTILINE := ["description"]
## Section a top-level field goes in, by name; anything else lands in "Other".
const GROUPS := {
	"Identity": ["id", "name", "description", "faction", "tier", "kind", "ultimate", "max_level", "from_unit", "building", "to_unit"],
	"Stats": ["hp", "mana", "armor", "speed", "sight", "radius", "movement", "flight_height", "supply", "base_stats", "per_level"],
	"Combat": ["attack", "abilities", "aura", "target", "target_filter", "trigger", "toggle", "effects", "cooldown", "range", "duration"],
	"Economy": ["cost", "build_time", "time", "gather", "income", "requires", "produces", "mutates", "tunnel"],
	"Tags": ["tags"],
}

var repo
var schemas: JsonSchema
var data_type := ""
var data: Dictionary = {}
## "$.attack.dmg" -> Label for inline errors
var _error_labels: Dictionary = {}
var _errors: Array[Dictionary] = []


func setup(r, s: JsonSchema) -> void:
	repo = r
	schemas = s
	add_theme_constant_override("separation", 16)


func show_record(t: String, d: Dictionary, errors: Array[Dictionary]) -> void:
	data_type = t
	data = d.duplicate(true)
	_errors = errors
	_error_labels.clear()
	for c in get_children():
		remove_child(c)
		c.queue_free()
	if d.is_empty():
		return
	var root_schema: Dictionary = schemas.resolve(schemas.root(t), schemas.base_of(t))[0]
	var props: Dictionary = root_schema.get("properties", {})
	var required: Array = root_schema.get("required", [])
	var placed := {}
	for group: String in GROUPS:
		var keys: Array = []
		for k: String in GROUPS[group]:
			if props.has(k) and (data.has(k) or required.has(k)):
				keys.append(k)
		if keys.is_empty():
			continue
		var body := W.section(self, group)
		for k: String in keys:
			_field(body, [k], props[k], schemas.base_of(t), required.has(k))
			placed[k] = true
	var rest: Array = []
	for k: String in props:
		if not placed.has(k) and (data.has(k) or required.has(k)):
			rest.append(k)
	if not rest.is_empty():
		var body := W.section(self, "Other")
		for k: String in rest:
			_field(body, [k], props[k], schemas.base_of(t), required.has(k))
	_add_optional_menu(props)
	# Errors whose field is not on screen (e.g. unknown fields) still need a home.
	var orphans: Array[String] = []
	for e in _errors:
		if not _error_labels.has(e["path"]):
			orphans.append("%s: %s" % [e["path"], e["message"]])
	if not orphans.is_empty():
		var body := W.section(self, "Other problems")
		for o in orphans:
			body.add_child(_error_label(o))


## Path of the field that has keyboard focus, so a rebuild can restore it.
func focused_path() -> String:
	var n: Node = get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	while n != null and n != self:
		if n.has_meta("field_path"):
			return n.get_meta("field_path")
		n = n.get_parent()
	return ""


func focus_path(p: String) -> void:
	if p.is_empty():
		return
	var found := _find_meta(self, p)
	if found is SpinBox:
		(found as SpinBox).get_line_edit().grab_focus()
	elif found is Control and (found as Control).focus_mode != Control.FOCUS_NONE:
		(found as Control).grab_focus()


func _find_meta(n: Node, p: String) -> Node:
	if n.has_meta("field_path") and n.get_meta("field_path") == p:
		return n
	for c in n.get_children():
		var f := _find_meta(c, p)
		if f != null:
			return f
	return null


func _add_optional_menu(props: Dictionary) -> void:
	var absent: Array[String] = []
	for k: String in props:
		if not data.has(k):
			absent.append(k)
	if absent.is_empty():
		return
	var mb := MenuButton.new()
	mb.text = "Add field"
	mb.icon = Icons.get_icon("add", 16, ETheme.ACCENT)
	mb.flat = false
	mb.tooltip_text = "Optional fields from the schema that this record does not set yet"
	var pm := mb.get_popup()
	for i in absent.size():
		pm.add_item(absent[i].replace("_", " ").capitalize(), i)
		var desc := str(schemas.resolve(props[absent[i]], schemas.base_of(data_type))[0].get("description", ""))
		pm.set_item_tooltip(i, desc)
	pm.id_pressed.connect(func(i: int) -> void:
		var k := absent[i]
		var d := data.duplicate(true)
		d[k] = _default_for(props[k], schemas.base_of(data_type), k)
		edited.emit(d, "Add %s" % k, ""))
	var h := HBoxContainer.new()
	h.add_child(mb)
	add_child(h)


# --- Field builders ---

func _path_str(path: Array) -> String:
	var s := "$"
	for p: Variant in path:
		s += "[%d]" % p if p is int else ".%s" % p
	return s


func _get_at(path: Array) -> Variant:
	var v: Variant = data
	for p: Variant in path:
		if v is Dictionary and (v as Dictionary).has(p):
			v = v[p]
		elif v is Array and p is int and p < (v as Array).size():
			v = v[p]
		else:
			return null
	return v


## Copy of the record with `value` at `path` (null removes the key).
func _with(path: Array, value: Variant) -> Dictionary:
	var d := data.duplicate(true)
	var parent: Variant = d
	for i in path.size() - 1:
		var p: Variant = path[i]
		if parent is Dictionary and not (parent as Dictionary).has(p):
			parent[p] = {}
		parent = parent[p]
	var last: Variant = path[-1]
	if value == null and parent is Dictionary:
		(parent as Dictionary).erase(last)
	elif value == null and parent is Array:
		(parent as Array).remove_at(last)
	else:
		parent[last] = value
	return d


func _emit(path: Array, value: Variant, merge: bool = false) -> void:
	var label := "Edit %s" % ".".join(PackedStringArray(path.map(func(p: Variant) -> String: return str(p))))
	edited.emit(_with(path, value), label, ("%s/%s" % [data.get("id", ""), _path_str(path)]) if merge else "")


func _field(parent: Control, path: Array, schema_v: Dictionary, base: String, required: bool) -> void:
	var r := schemas.resolve(schema_v, base)
	var schema: Dictionary = r[0]
	base = r[1]
	var key: String = str(path[-1])
	var value: Variant = _get_at(path)
	var label := pretty(key)
	var tip := str(schema.get("description", ""))
	var t: Variant = schema.get("type", "")
	var ref_types := _ref_types(path)
	var control: Control
	if path.size() == 1 and key == "id":
		control = _id_editor(value)
	elif ref_types.size() > 0 and t == "array":
		control = _ref_list(path, value, ref_types, schema)
	elif ref_types.size() > 0:
		control = _ref_picker(path, value, ref_types)
	elif schema.has("enum"):
		control = _enum_picker(path, value, schema["enum"])
	elif t == "object" and key == "cost":
		control = _cost_editor(path, value)
	elif t == "object" and schema.has("properties"):
		_object_section(parent, path, schema, base, required, label, tip)
		return
	elif t == "array" and schema.get("items", {}) is Dictionary and _items_enum(schema, base).size() > 0:
		control = _enum_set(path, value, _items_enum(schema, base))
	elif t == "array" and key == "effects":
		_effects_editor(parent, path, value)
		return
	elif t == "array":
		control = _tag_list(path, value)
	elif t == "boolean":
		var cb := CheckBox.new()
		cb.button_pressed = bool(value)
		cb.text = "Yes" if value else "No"
		cb.toggled.connect(func(on: bool) -> void: _emit(path, on))
		control = cb
	elif t == "integer" or t == "number":
		control = _number(path, value, schema, t == "integer")
	elif MULTILINE.has(key):
		var te := TextEdit.new()
		te.text = str(value) if value != null else ""
		te.custom_minimum_size.y = 58
		te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		te.focus_exited.connect(func() -> void:
			if te.text != str(_get_at(path) if _get_at(path) != null else ""):
				_emit(path, te.text if not te.text.is_empty() else null))
		control = te
	else:
		var le := LineEdit.new()
		le.text = str(value) if value != null else ""
		var apply := func() -> void:
			if le.text != str(_get_at(path) if _get_at(path) != null else ""):
				_emit(path, le.text)
		le.text_submitted.connect(func(_t: String) -> void: apply.call())
		le.focus_exited.connect(apply)
		control = le
	_row(parent, path, label, control, tip, required)


## Field names as a designer would write them.
static func pretty(key: String) -> String:
	const SPECIAL := {"hp": "HP", "id": "Id", "dmg": "Damage", "per_level": "Per level", "base_stats": "Base stats",
		"build_time": "Build time", "from_unit": "From unit", "to_unit": "To unit", "max_level": "Max level",
		"target_filter": "Target filter", "flight_height": "Flight height", "travel_time": "Travel time"}
	return SPECIAL.get(key, key.replace("_", " ").capitalize())


func _row(parent: Control, path: Array, label: String, control: Control, tip: String, required: bool) -> void:
	control.set_meta("field_path", _path_str(path))
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 2)
	var h := W.row(wrap, label, control, tip, 120)
	if required:
		(h.get_child(0) as Label).add_theme_color_override("font_color", ETheme.TEXT)
	elif path.size() >= 1:
		var rm := W.icon_button("close", "Remove this optional field")
		rm.flat = true
		rm.custom_minimum_size = Vector2(26, 26)
		rm.icon = Icons.get_icon("close", 12, ETheme.TEXT_DIM)
		rm.pressed.connect(func() -> void: edited.emit(_with(path, null), "Remove %s" % path[-1], ""))
		h.add_child(rm)
	_attach_errors(wrap, path, control)
	parent.add_child(wrap)


func _attach_errors(wrap: Control, path: Array, control: Control) -> void:
	var p := _path_str(path)
	var msgs: PackedStringArray = []
	for e in _errors:
		var ep: String = e["path"]
		if ep == p or (ep.begins_with(p + "[") and not _error_labels.has(ep)):
			msgs.append(e["message"])
			_error_labels[ep] = true
	if msgs.is_empty():
		return
	var l := _error_label(" · ".join(msgs))
	l.custom_minimum_size.x = 0
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 124)
	m.add_child(l)
	wrap.add_child(m)
	_error_labels[p] = l
	var outline := ETheme.box(Color("#2a1b1b"), 4, ETheme.ERROR, 1, 8, 5)
	if control is LineEdit or control is SpinBox:
		var le: LineEdit = control if control is LineEdit else (control as SpinBox).get_line_edit()
		le.add_theme_stylebox_override("normal", outline)


func _error_label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_color", ETheme.ERROR)
	l.add_theme_font_size_override("font_size", 12)
	return l


func _object_section(parent: Control, path: Array, schema: Dictionary, base: String, required: bool, label: String, tip: String) -> void:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", ETheme.box(Color("#1f2226"), 5, ETheme.BORDER, 1, 10, 8))
	var v := VBoxContainer.new()
	box.add_child(v)
	var head := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.tooltip_text = tip
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	l.add_theme_color_override("font_color", ETheme.ACCENT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(l)
	if not required:
		var rm := W.icon_button("close", "Remove %s" % label.to_lower())
		rm.flat = true
		rm.icon = Icons.get_icon("close", 12, ETheme.TEXT_DIM)
		rm.custom_minimum_size = Vector2(24, 24)
		rm.pressed.connect(func() -> void: edited.emit(_with(path, null), "Remove %s" % path[-1], ""))
		head.add_child(rm)
	v.add_child(head)
	var props: Dictionary = schema.get("properties", {})
	var req: Array = schema.get("required", [])
	var obj: Variant = _get_at(path)
	var absent: Array[String] = []
	for k: String in props:
		if (obj is Dictionary and (obj as Dictionary).has(k)) or req.has(k):
			_field(v, path + [k], props[k], base, req.has(k))
		else:
			absent.append(k)
	if not absent.is_empty():
		var mb := MenuButton.new()
		mb.text = "Add %s field" % label.to_lower()
		mb.flat = true
		mb.add_theme_color_override("font_color", ETheme.TEXT_DIM)
		for i in absent.size():
			mb.get_popup().add_item(absent[i].replace("_", " ").capitalize(), i)
		mb.get_popup().id_pressed.connect(func(i: int) -> void:
			var k := absent[i]
			edited.emit(_with(path + [k], _default_for(props[k], base, k)), "Add %s" % k, ""))
		v.add_child(mb)
	_attach_errors(v, path, null)
	parent.add_child(box)


func _number(path: Array, value: Variant, schema: Dictionary, integer: bool) -> SpinBox:
	var s := SpinBox.new()
	s.rounded = integer
	s.step = 1.0 if integer else 0.05
	s.min_value = float(schema.get("minimum", schema.get("exclusiveMinimum", -100000)))
	s.max_value = float(schema.get("maximum", 1000000))
	s.allow_greater = not schema.has("maximum")
	s.allow_lesser = false
	s.value = float(value) if value != null else s.min_value
	s.select_all_on_focus = true
	s.custom_arrow_step = 1.0
	s.value_changed.connect(func(x: float) -> void:
		var v: Variant = int(x) if integer else _tidy_float(x)
		_emit(path, v, true))
	return s


## Floats keep the form they would have in hand-written data (2.5, not 2.4999).
static func _tidy_float(x: float) -> float:
	return snappedf(x, 0.001)


func _enum_picker(path: Array, value: Variant, options: Array) -> OptionButton:
	var o := OptionButton.new()
	for opt: Variant in options:
		o.add_item(str(opt))
	var i := options.find(value)
	if i < 0:
		o.add_item("(not set)")
		i = o.item_count - 1
	o.select(i)
	o.item_selected.connect(func(idx: int) -> void:
		if idx < options.size():
			_emit(path, options[idx]))
	return o


func _items_enum(schema: Dictionary, base: String) -> Array:
	var items: Dictionary = schemas.resolve(schema.get("items", {}), base)[0]
	return items.get("enum", [])


func _enum_set(path: Array, value: Variant, options: Array) -> HBoxContainer:
	var h := HBoxContainer.new()
	var cur: Array = value if value is Array else []
	for opt: Variant in options:
		var cb := CheckBox.new()
		cb.text = str(opt)
		cb.button_pressed = cur.has(opt)
		cb.toggled.connect(func(on: bool) -> void:
			var next: Array = []
			for o2: Variant in options:
				if (o2 == opt and on) or (o2 != opt and cur.has(o2)):
					next.append(o2)
			_emit(path, next if not next.is_empty() else null))
		h.add_child(cb)
	return h


func _id_editor(value: Variant) -> LineEdit:
	var le := LineEdit.new()
	le.text = str(value)
	le.tooltip_text = "Renaming updates every reference to this id across data/."
	var apply := func() -> void:
		var nid := le.text.strip_edges()
		if nid != str(data.get("id", "")):
			rename_requested.emit(nid)
	le.text_submitted.connect(func(_t: String) -> void: apply.call())
	le.focus_exited.connect(apply)
	return le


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


func _default_for(schema_v: Dictionary, base: String, key: String) -> Variant:
	var schema: Dictionary = schemas.resolve(schema_v, base)[0]
	if schema.has("enum"):
		return schema["enum"][0]
	match schema.get("type", ""):
		"integer":
			return int(schema.get("minimum", 0))
		"number":
			return float(schema.get("minimum", 0.0)) if schema.has("minimum") else 1.0
		"boolean":
			return false
		"array":
			return []
		"object":
			if key == "cost":
				return {"food": 0, "minerals": 0}
			var out := {}
			var props: Dictionary = schema.get("properties", {})
			for r: String in schema.get("required", []):
				out[r] = _default_for(props.get(r, {}), base, r)
			return out
	return "" if key != "name" else str(data.get("id", "")).capitalize()
