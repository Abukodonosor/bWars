## Top of the HUD as one full-width row of containers (no absolute
## positions): menu buttons and mode on the left, the game clock and the
## day/night dial in the middle, resources (food, minerals, supply) on the
## right. Left and right columns share the spare width equally, so the clock
## stays centred while nothing can overlap. Below COMPACT_WIDTH the resource
## captions hide (their tooltips stay) so 1280x720 still fits.
extends HBoxContainer

const DayDial = preload("day_dial.gd")
const CostRow = preload("cost_row.gd")
const ResGlyphs = preload("res_glyphs.gd")

const COMPACT_WIDTH := 1500.0
const RES_TIPS := {"Food": "Food (green leaf): gathered from food sources, spent on units and buildings.",
	"Minerals": "Minerals (blue crystal): mined from crystal patches, spent on units and buildings.",
	"Supply": "Supply (gold bug head): used / cap. Units use it; supply buildings raise the cap."}
const MARGIN := 8.0

var left: HBoxContainer
var right: HBoxContainer
var clock_bar: PanelContainer
var dial: Control
var phase_label: Label
var _top_bar: Control
var _dial_refresh := 0.0


## `top_bar` (resources) and `clock_label` move in from hud.tscn.
func build(top_bar: Control, clock_label: Label, clock_icon: Control) -> void:
	name = "TopStrip"
	set_anchors_preset(Control.PRESET_TOP_WIDE)
	offset_left = MARGIN
	offset_right = -MARGIN
	offset_top = 4.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 12)
	left = _column(BoxContainer.ALIGNMENT_BEGIN)
	left.name = "TopLeft"
	clock_bar = PanelContainer.new()
	clock_bar.name = "ClockBar"
	clock_bar.theme_type_variation = &"TopBarPanel"
	clock_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(clock_bar)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	clock_bar.add_child(row)
	clock_icon.reparent(row, false)
	clock_label.reparent(row, false)
	dial = DayDial.new()
	dial.name = "DayDial"
	row.add_child(dial)
	phase_label = Label.new()
	phase_label.name = "DayNight"
	phase_label.theme_type_variation = &"MutedLabel"
	phase_label.custom_minimum_size.x = 44
	row.add_child(phase_label)
	right = _column(BoxContainer.ALIGNMENT_END)
	right.name = "TopRight"
	_top_bar = top_bar
	top_bar.reparent(right, false)
	top_bar.size_flags_horizontal = Control.SIZE_SHRINK_END
	_style_resources(top_bar)
	var sep: Node = top_bar.get_node_or_null("Row/Sep")
	if sep != null:
		sep.queue_free()


## 24 px glyphs and bold outlined numbers in each resource's colour.
func _style_resources(top_bar: Control) -> void:
	for r: String in RES_TIPS:
		var icon := top_bar.get_node_or_null("Row/%sIcon" % r) as Control
		var value := top_bar.get_node_or_null("Row/%sValue" % r) as Label
		if icon != null:
			icon.custom_minimum_size = Vector2(24, 24)
			icon.tooltip_text = RES_TIPS[r]
			icon.mouse_filter = Control.MOUSE_FILTER_PASS
		if value != null:
			CostRow.style_label(value, ResGlyphs.COLORS[r.to_lower()], value.get_theme_font_size("font_size"))
			value.tooltip_text = RES_TIPS[r]


func _column(align: BoxContainer.AlignmentMode) -> HBoxContainer:
	var c := HBoxContainer.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_stretch_ratio = 1.0
	c.alignment = align
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_theme_constant_override("separation", 6)
	add_child(c)
	return c


## Hides resource captions on narrow screens.
func fit(width: float) -> void:
	var compact := width < COMPACT_WIDTH
	for n in _top_bar.get_node("Row").get_children():
		if n.name.ends_with("Caption"):
			n.visible = not compact


## Phase and dial from the world, once a second (indicator() walks ticks).
func update(world, delta: float) -> void:
	_dial_refresh -= delta
	if _dial_refresh > 0.0:
		return
	_dial_refresh = 1.0
	if not world.has_method("day_phase"):
		dial.visible = false
		phase_label.text = ""
		return
	var info: Dictionary = world.day_night_indicator() if world.has_method("day_night_indicator") else {}
	var on: bool = info.get("enabled", true)
	dial.visible = on
	var phase: String = world.day_phase()
	phase_label.text = phase.capitalize() if on else ""
	var tip := "%s" % phase.capitalize()
	var secs: float = info.get("seconds_to_next_phase", -1.0)
	if secs >= 0.0:
		tip += ": %s in %ds" % [str(info.get("next_phase", "")).capitalize(), roundi(secs)]
	dial.set_state(world.day_progress(), phase, tip)


## Every opaque piece, for hud.is_over_hud.
func panels() -> Array[Control]:
	var out: Array[Control] = [clock_bar, _top_bar]
	for n in left.get_children():
		if n is Control and (n as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE:
			out.append(n)
	return out
