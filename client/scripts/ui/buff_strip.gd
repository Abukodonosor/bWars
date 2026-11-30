## The selection block's buff / debuff strip (selection_details.gd puts it
## in the name row, right of the name): always there, one fixed size, so
## the stat block, the bars and the spell strip never move when an effect
## comes or goes. Holds SLOTS icons (buff_icon.gd, 24 px, made once,
## placed by hand); with more effects the last slot reads "+N". Nothing is
## added or freed at runtime and an icon only redraws when its data changes.
extends Control

const BuffIcon = preload("buff_icon.gd")

const SLOTS := 6
const GAP := 3.0

var _icons: Array = []
var _more: Label


func _init() -> void:
	name = "BuffStrip"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(SLOTS * BuffIcon.SIDE + (SLOTS - 1) * GAP, BuffIcon.SIDE)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for i in SLOTS:
		var icon := BuffIcon.new()
		icon.position = Vector2(i * (BuffIcon.SIDE + GAP), 0)
		icon.size = Vector2(BuffIcon.SIDE, BuffIcon.SIDE)
		icon.visible = false
		add_child(icon)
		_icons.append(icon)
	_more = Label.new()
	_more.position = _icons[SLOTS - 1].position
	_more.size = Vector2(BuffIcon.SIDE, BuffIcon.SIDE)
	_more.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_more.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_more.add_theme_font_size_override("font_size", 12)
	_more.add_theme_color_override("font_color", Color("ffcf5a"))
	_more.visible = false
	add_child(_more)


## buffs: ability_state Buffs; abilities: data.abilities (for names).
func show_buffs(buffs: Array, abilities: Dictionary, tick_rate: int) -> void:
	var over := buffs.size() > SLOTS
	var shown := SLOTS - 1 if over else mini(buffs.size(), SLOTS)
	for i in SLOTS:
		var on := i < shown
		if _icons[i].visible != on:
			_icons[i].visible = on
		if on:
			_icons[i].show_buff(buffs[i], abilities.get(buffs[i].ability_id), tick_rate)
	var more := "+%d" % (buffs.size() - shown) if over else ""
	if _more.text != more:
		_more.text = more
		_more.tooltip_text = "%d more effects" % (buffs.size() - shown) if over else ""
	if _more.visible != over:
		_more.visible = over


## Visible icons (tests).
func shown() -> int:
	return _icons.filter(func(i) -> bool: return i.visible).size()
