## The main menu's title block, left-aligned: BUG WARS in gold (or the
## player's own menu_logo art), a thin gold rule fading to the right, the
## subtitle, and one small pip per playable race in its colour (hover for
## the name). The title text sizes itself to the width it is given and
## draws only inside its own rect, so it can never be clipped.
extends VBoxContainer

const Art = preload("res://scripts/ui/main_menu_art.gd")
const Style = preload("res://scripts/ui/menu_style.gd")

const SUBTITLE := "Every soldier was a worker once."
## The races as the menu shows them: name and colour.
const RACES := [
	["Red Ants", Color("d0402f")], ["Yellow Ants", Color("e8c23a")], ["Spiders", Color("8c5ad8")],
	["Termites", Color("b0582a")], ["Centipedes", Color("5fb24a")], ["Wasps", Color("e8a33a")],
	["Parasites", Color("a3203a")],
]


class TitleText extends Control:
	const FACE := Color("ffcf5a")
	const HIGHLIGHT := Color("fff0c0")
	const BEVEL := Color("6b4210")
	const OUTLINE := Color(0.05, 0.03, 0.01)
	var text := "BUG WARS"
	var max_size := 112
	var _font: FontVariation

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(300, 84)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_font = FontVariation.new()
		_font.base_font = get_theme_default_font()
		_font.variation_embolden = 0.7
		_font.spacing_glyph = 4
		resized.connect(queue_redraw)

	func font_size() -> int:
		var at100 := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 100).x + 8.0
		var fit := int(100.0 * (size.x - 12.0) / maxf(at100, 1.0))
		return clampi(mini(fit, int(size.y * 0.95)), 24, max_size)

	func _draw() -> void:
		var fs := font_size()
		var asc := _font.get_ascent(fs)
		var desc := _font.get_descent(fs)
		var base := Vector2(6.0, (size.y + asc - desc) / 2.0)
		var ci := get_canvas_item()
		var ow := maxi(3, fs / 16)
		_font.draw_string_outline(ci, base + Vector2(0, fs * 0.05), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ow * 2, Color(0, 0, 0, 0.5))
		_font.draw_string_outline(ci, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ow, OUTLINE)
		_font.draw_string(ci, base + Vector2(0, maxf(1.5, fs * 0.03)), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, BEVEL)
		_font.draw_string(ci, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, FACE)
		_font.draw_string(ci, base - Vector2(0, maxf(1.0, fs * 0.012)), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(HIGHLIGHT, 0.35))


class Rule extends Control:
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(0, 2)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL

	func _draw() -> void:
		var g := Color("d9a441")
		var clear := Color(g, 0.0)
		draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]),
			PackedColorArray([g, clear, clear, g]))


## True when the player's own logo replaced the text title.
var logo := false


func _ready() -> void:
	name = "TitleBlock"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 6)
	var tex := Art.texture("menu_logo")
	logo = tex != null
	if logo:
		var r := TextureRect.new()
		r.name = "Logo"
		r.texture = tex
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
		r.custom_minimum_size = Vector2(360, 96)
		r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(r)
	else:
		var t := TitleText.new()
		t.name = "Title"
		add_child(t)
	add_child(Rule.new())
	var sub := Style.text(SUBTITLE, true, 19)
	sub.name = "Subtitle"
	sub.autowrap_mode = TextServer.AUTOWRAP_OFF
	sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sub.add_theme_color_override("font_color", Color("cdb88a"))
	add_child(sub)
	add_child(_pips())


static func _pips() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "RacePips"
	row.add_theme_constant_override("separation", 6)
	for r: Array in RACES:
		# A taller invisible hover area around the thin pip, for the tooltip.
		var hit := Control.new()
		hit.name = (r[0] as String).replace(" ", "")
		hit.custom_minimum_size = Vector2(22, 14)
		hit.tooltip_text = r[0]
		hit.mouse_filter = Control.MOUSE_FILTER_STOP
		var pip := ColorRect.new()
		pip.color = r[1]
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pip.anchor_right = 1.0
		pip.anchor_top = 0.5
		pip.anchor_bottom = 0.5
		pip.offset_top = -2.0
		pip.offset_bottom = 2.0
		hit.add_child(pip)
		row.add_child(hit)
	return row
