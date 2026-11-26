## Match setup "Game options" foldout: a dimmed overlay over the setup with
## a Preset dropdown (Classic Strategy by default, Combat Sim, Sandbox,
## mods' presets) and every option of match_options.gd (game speed, fog,
## day/night, raids, creeps, heroes, loot, starting resources, win, ...) as
## a toggle, dropdown or spin box in two pairs per row, so it never needs a
## scroll at 1280x720. "Reset to Classic" restores the default game.
## Emits changed() whenever the preset or a value changes.
extends Control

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
var _done: Button


func setup(all_modes: Array, mode_id: String, saved: Dictionary = {}) -> void:
	modes = all_modes
	name = "MatchOptions"
	visible = false
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var holder := VBoxContainer.new()
	center.add_child(holder)
	var box := Style.panel(holder, 1000.0)
	box.add_theme_constant_override("separation", 10)
	box.add_child(Style.heading("Game options"))
	var g := Style.grid(4)
	box.add_child(g)
	_presets = MatchOptions.presets(modes)
	_preset_pick = Style.options(_presets.map(func(m: Dictionary) -> String: return str(m["id"])),
		_presets.map(func(m: Dictionary) -> String: return str(m.get("name", m["id"]))))
	_preset_pick.name = "Presets"
	_preset_pick.item_selected.connect(func(i: int) -> void: use_mode(str(_presets[i]["id"])))
	Style.row(g, "Preset", _preset_pick, "Start from a ruleset; every option can still be changed.")
	for o: Array in MatchOptions.OPTIONS:
		Style.row(g, _short(o[1]), _make(o), o[4] if not str(o[4]).is_empty() else o[1])
	var row := Style.button_row(box)
	var reset := Style.button("Reset to Classic", func() -> void: use_mode(MatchOptions.PRIMARY))
	reset.name = "ResetToClassic"
	row.add_child(reset)
	_done = Style.button("Done", close)
	_done.name = "Done"
	row.add_child(_done)
	use_mode(mode_id, saved)


## Labels short enough for a four-column grid (the tooltip keeps the long one).
static func _short(label: String) -> String:
	return label.replace("Evolution needs combat experience", "XP-gated evolution") \
		.replace("Raids and neutral pressure", "Raids").replace("Time limit (minutes, 0 = none)", "Time limit (min)") \
		.replace("Starting resources (%)", "Start resources %")


func open() -> void:
	visible = true
	_done.grab_focus.call_deferred()


func close() -> void:
	visible = false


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
	_preset_pick.select(i)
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


## Values that differ from the mode (what is saved and launched).
func changed_values() -> Dictionary:
	var base := MatchOptions.defaults(mode)
	var out := {}
	for k: String in values:
		if not MatchOptions.Rules._same(base.get(k), values[k]):
			out[k] = values[k]
	return out


## One line for the setup screen: "Classic Strategy · Fog: Normal · ...".
func summary() -> String:
	var bits: Array[String] = [str(mode.get("name", mode_id()))]
	bits.append("Speed " + MatchOptions.label_of(str(values.get("speed", ""))))
	bits.append("Fog " + MatchOptions.label_of(str(values.get("fog", ""))))
	bits.append("Day/night " + ("on" if bool(values.get("day_night", false)) else "off"))
	bits.append("Raids " + MatchOptions.label_of(str(values.get("raids", ""))))
	var n := changed_values().size()
	if n > 0:
		bits.append("%d changed" % n)
	return "  ·  ".join(bits)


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
	c.custom_minimum_size.x = 170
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


func _unhandled_input(event: InputEvent) -> void:
	if visible and Style.is_back(event):
		close()
		get_viewport().set_input_as_handled()
