## The lobby log window: three tabs (All, Slots, Map) over one scrolling
## list of lines; each line carries its tab so the view can filter.
extends VBoxContainer

const LT = preload("res://scripts/ui/lobby/lobby_theme.gd")

const TABS: Array[String] = ["All", "Slots", "Map"]
const KEEP := 60

var _lines: Array = []
var _tab := "All"
var _text: RichTextLabel
var _buttons := {}


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	custom_minimum_size.x = 260
	add_theme_constant_override("separation", 4)
	var bar := HBoxContainer.new()
	add_child(bar)
	var group := ButtonGroup.new()
	for t in TABS:
		var b := Button.new()
		b.text = t
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size = Vector2(72, 28)
		b.add_theme_font_size_override("font_size", LT.SMALL)
		b.pressed.connect(func() -> void: _show(t))
		bar.add_child(b)
		_buttons[t] = b
	(_buttons["All"] as Button).button_pressed = true
	_text = RichTextLabel.new()
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text.custom_minimum_size.y = 150
	_text.scroll_following = true
	_text.add_theme_font_size_override("normal_font_size", LT.SMALL + 1)
	add_child(_text)


## `tab`: "Slots" or "Map" (every line also shows under All).
func add(line: String, tab := "Slots") -> void:
	_lines.append([tab, line])
	if _lines.size() > KEEP:
		_lines.pop_front()
	if _tab == "All" or _tab == tab:
		_text.append_text(line + "\n")


func _show(tab: String) -> void:
	_tab = tab
	_text.clear()
	for l: Array in _lines:
		if tab == "All" or l[0] == tab:
			_text.append_text(str(l[1]) + "\n")
