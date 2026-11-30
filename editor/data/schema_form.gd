## A form generated from a JSON schema: one editor per property, nested
## objects as sub-sections, id references as pickers, errors shown under the
## field they belong to.
##
## The form never mutates the record it shows. Every edit builds a changed
## copy and emits `edited`; the data editor applies it to the DataRepo and
## records the undo step, then calls show_record() again.
extends "schema_form_widgets.gd"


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
