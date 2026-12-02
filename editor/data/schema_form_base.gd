## State, record helpers, inline errors and the simple field editors of
## schema_form.gd (split out to keep files short). Chain: schema_form_base.gd
## <- schema_form_widgets.gd <- schema_form.gd; always instantiate schema_form.gd.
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
