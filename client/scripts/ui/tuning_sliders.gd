## The tuning sliders (tuning_view.gd keys), shared by the Options tab and
## the F6 panel: preset buttons (Classic, Faster, Brutal, Epic), Reset all,
## then one row per key in groups: name, slider, value ("x1.30") and a
## per-slider reset. Emits `changed` with every value after each edit.
extends VBoxContainer

const TuningView = preload("res://scripts/tuning_view.gd")
const Style = preload("res://scripts/ui/menu_style.gd")

signal changed(values: Dictionary)

## key -> float, every key.
var values := {}
var _sliders := {}
var _labels := {}
var _resets := {}
var _syncing := false


## compact: smaller rows for the in-match panel.
func build(start: Dictionary, compact := false) -> void:
	name = "TuningSliders"
	add_theme_constant_override("separation", 4)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	add_child(row)
	for p: String in TuningView.PRESET_NAMES:
		var b := _small(p.capitalize(), func() -> void: set_values(TuningView.resolve(p, {}), true))
		b.name = "Preset" + p.capitalize()
		b.tooltip_text = TuningView.PRESET_TIPS.get(p, "")
		row.add_child(b)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(gap)
	var all := _small("Reset all", func() -> void: set_values(TuningView.resolve("classic", {}), true))
	all.name = "ResetAll"
	all.tooltip_text = "Every multiplier back to 1.0 (Classic)"
	row.add_child(all)
	var px := 14 if compact else 16
	for g: Array in TuningView.GROUPS:
		var head := Label.new()
		head.text = g[0]
		head.add_theme_color_override("font_color", Style.GOLD)
		head.add_theme_font_size_override("font_size", px)
		add_child(head)
		for k: String in g[1]:
			if TuningView.keys().has(k):
				_row(k, px, compact)
	set_values(TuningView.resolve("classic", start), false)


func _small(t: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_press)
	return b


func _row(k: String, px: int, compact: bool) -> void:
	var r := HBoxContainer.new()
	r.name = "Row_" + k
	r.add_theme_constant_override("separation", 8)
	add_child(r)
	var l := Label.new()
	l.text = TuningView.label(k)
	l.custom_minimum_size.x = 150 if compact else 190
	l.add_theme_font_size_override("font_size", px)
	r.add_child(l)
	var s := HSlider.new()
	s.name = "Slider"
	s.min_value = TuningView.MIN
	s.max_value = TuningView.MAX
	s.step = TuningView.STEP
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.custom_minimum_size.x = 140 if compact else 260
	s.focus_mode = Control.FOCUS_NONE
	s.value_changed.connect(func(val: float) -> void: _edit(k, val))
	r.add_child(s)
	var v := Label.new()
	v.custom_minimum_size.x = 56
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.add_theme_font_size_override("font_size", px)
	r.add_child(v)
	var reset := _small("↺", func() -> void: _edit(k, 1.0, true))
	reset.name = "Reset"
	reset.tooltip_text = "%s back to 1.0" % TuningView.label(k)
	r.add_child(reset)
	_sliders[k] = s
	_labels[k] = v
	_resets[k] = reset


func _edit(k: String, v: float, move_slider := false) -> void:
	if _syncing:
		return
	values[k] = snappedf(v, 0.01)
	if move_slider:
		_syncing = true
		(_sliders[k] as HSlider).value = v
		_syncing = false
	_show(k)
	changed.emit(values.duplicate())


func _show(k: String) -> void:
	var v := float(values.get(k, 1.0))
	var l: Label = _labels[k]
	l.text = "x%.2f" % v
	var same := is_equal_approx(v, 1.0)
	l.add_theme_color_override("font_color", Style.TEXT if same else Style.GOLD)
	(_resets[k] as Button).disabled = same


## Every value at once (presets, Reset all, load); `emit` reports it.
func set_values(v: Dictionary, emit := false) -> void:
	values = TuningView.resolve("classic", v)
	_syncing = true
	for k: String in _sliders:
		(_sliders[k] as HSlider).value = float(values[k])
		_show(k)
	_syncing = false
	if emit:
		changed.emit(values.duplicate())
