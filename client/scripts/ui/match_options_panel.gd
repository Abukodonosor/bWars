## The match setup's Options panel: a Presets dropdown (Classic Strategy by
## default, Combat Sim, Sandbox, mods' presets), every option of
## match_options.gd as a toggle, dropdown or slider, and "Reset to classic".
## Emits changed() whenever the preset or a value changes.
extends VBoxContainer

const MatchOptions = preload("res://scripts/ui/match_options.gd")
const Style = preload("res://scripts/ui/menu_style.gd")

signal changed

var modes: Array = []
var mode: Dictionary = {}
## Current option values ({id: value}).
var values := {}
var _preset_pick: OptionButton
var _presets: Array[Dictionary] = []
var _controls := {}
var _syncing := false


func setup(all_modes: Array, mode_id: String, saved: Dictionary = {}) -> void:
	modes = all_modes
	name = "MatchOptions"
	add_theme_constant_override("separation", 8)
	add_child(Style.text("Options", false, Style.HEADING_SIZE))
	var g := Style.grid()
	add_child(g)
	_presets = MatchOptions.presets(modes)
	_preset_pick = Style.options(_presets.map(func(m: Dictionary) -> String: return str(m["id"])),
		_presets.map(func(m: Dictionary) -> String: return str(m.get("name", m["id"]))))
	_preset_pick.name = "Presets"
	_preset_pick.item_selected.connect(func(i: int) -> void: use_mode(str(_presets[i]["id"])))
	Style.row(g, "Preset", _preset_pick, "Start from a ruleset; every option below can still be changed.")
	for o: Array in MatchOptions.OPTIONS:
		Style.row(g, o[1], _make(o), o[4])
	var reset := Style.button("Reset to classic", func() -> void: use_mode(MatchOptions.PRIMARY))
	reset.name = "ResetToClassic"
	reset.custom_minimum_size = Vector2(220, 42)
	add_child(reset)
	use_mode(mode_id, saved)


## Switches to a mode's defaults (plus `saved` values on top).
func use_mode(mode_id: String, saved: Dictionary = {}) -> void:
	mode = MatchOptions.find_mode(modes, mode_id)
	if mode.is_empty():
		mode = MatchOptions.find_mode(modes, MatchOptions.PRIMARY)
	values = MatchOptions.defaults(mode)
	values.merge(saved, true)
	var i := -1
	for k in _presets.size():
		if _presets[k]["id"] == mode.get("id"):
			i = k
	_syncing = true
	_preset_pick.select(i if i >= 0 else -1)
	for id: String in _controls:
		_show(id)
	_syncing = false
	changed.emit()


func mode_id() -> String:
	return str(mode.get("id", MatchOptions.PRIMARY))


func overrides() -> Dictionary:
	return MatchOptions.to_overrides(mode, values)


func flags() -> PackedStringArray:
	return MatchOptions.flags(mode, values)


## Values that differ from the mode (what is saved).
func changed_values() -> Dictionary:
	var base := MatchOptions.defaults(mode)
	var out := {}
	for k: String in values:
		if not MatchOptions.Rules._same(base.get(k), values[k]):
			out[k] = values[k]
	return out


func set_value(id: String, v: Variant) -> void:
	if _syncing:
		return
	values[id] = v
	_controls_enable()
	changed.emit()


func _make(o: Array) -> Control:
	var id: String = o[0]
	var c: Control
	match o[2]:
		"enum":
			var ob := Style.options(o[3], (o[3] as Array).map(func(v: String) -> String: return MatchOptions.label_of(v)))
			ob.item_selected.connect(func(i: int) -> void: set_value(id, o[3][i]))
			c = ob
		"bool":
			var cb := CheckButton.new()
			cb.toggled.connect(func(on: bool) -> void: set_value(id, on))
			c = cb
		_:
			var s := SpinBox.new()
			s.min_value = o[3][0]
			s.max_value = o[3][1]
			s.step = o[3][2]
			s.value_changed.connect(func(v: float) -> void: set_value(id, int(v)))
			c = s
	c.name = id
	_controls[id] = c
	return c


func _show(id: String) -> void:
	var c: Control = _controls[id]
	var v: Variant = values.get(id)
	if c is OptionButton:
		(c as OptionButton).select(maxi(0, (MatchOptions.option(id)[3] as Array).find(str(v))))
	elif c is CheckButton:
		(c as CheckButton).button_pressed = bool(v)
	elif c is SpinBox:
		(c as SpinBox).value = float(v) if v != null else 0.0
	_controls_enable()


func _controls_enable() -> void:
	if _controls.has("hero_level"):
		(_controls["hero_level"] as SpinBox).editable = bool(values.get("heroes", true))
	if _controls.has("survive_minutes"):
		(_controls["survive_minutes"] as SpinBox).editable = values.get("win") == "survive"
