## "Your faction": one toggle tile per playable side (each species, plus
## factions without species) with its colour swatch, and the picked side's
## description below. Sides the current rules forbid are disabled.
extends VBoxContainer

const Style = preload("res://scripts/ui/menu_style.gd")

signal changed

var sides: Array[Dictionary] = []
var desc: Label
var _tiles: Array[Button] = []
var _group := ButtonGroup.new()
var _pick := 0


func setup(all_sides: Array[Dictionary], prefer: String) -> void:
	name = "SidePicker"
	sides = all_sides
	add_theme_constant_override("separation", 8)
	add_child(Style.heading("Your faction"))
	var g := Style.grid(3)
	g.add_theme_constant_override("h_separation", 8)
	add_child(g)
	for i in sides.size():
		g.add_child(_tile(i))
	desc = Style.text("", true, 15)
	desc.name = "SideInfo"
	desc.custom_minimum_size = Vector2(0, 44)
	desc.max_lines_visible = 2
	desc.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(desc)
	select(prefer)


func _tile(i: int) -> Button:
	var s: Dictionary = sides[i]
	var b := Button.new()
	b.name = "Side_" + str(s["value"])
	b.toggle_mode = true
	b.button_group = _group
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(150, 44)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.tooltip_text = str(s["description"])
	b.toggled.connect(func(on: bool) -> void:
		if on:
			_pick = i
			_show())
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	row.add_child(Style.swatch(s["color"]))
	var l := Style.text(str(s["name"]), false, 17)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(l)
	b.add_child(row)
	_tiles.append(b)
	return b


func select(value: String) -> void:
	var i := sides.map(func(s: Dictionary) -> String: return s["value"]).find(value)
	_pick = maxi(i, 0)
	if _pick < _tiles.size():
		_tiles[_pick].button_pressed = true
	_show()


func value() -> String:
	return str(sides[_pick]["value"]) if _pick < sides.size() else ""


func picked() -> Dictionary:
	return sides[_pick] if _pick < sides.size() else {}


## Disables tiles not in `allowed` (side values); moves off a disabled pick.
func set_allowed(allowed: Array) -> void:
	for i in _tiles.size():
		_tiles[i].disabled = not allowed.has(sides[i]["value"])
	if _pick < _tiles.size() and _tiles[_pick].disabled and not allowed.is_empty():
		select(str(allowed[0]))


func _show() -> void:
	if desc != null and _pick < sides.size():
		desc.text = str(sides[_pick]["description"])
	changed.emit()
