## The one cost display: "icon number icon number ..." for food, minerals and
## supply (plus time), numbers bold with a dark outline in the resource
## colour, red number and red-tinted icon when the player cannot afford it.
## Supply reads as a change to free supply: "-2" for a unit that uses two,
## "+8" for a building that gives eight, greyed when zero.
## make() builds Controls (tooltips, panels); draw_row() paints straight onto
## a CanvasItem (command buttons, evolve nodes) so cards that rebuild every
## 0.25 s add no nodes.
##
## opt: {"px": icon size, "font": font size, "have": player resources,
##       "supply": used (key present = show), "gives": supply given,
##       "time": seconds, "dim": grey all, "supply_short": bool}
extends RefCounted

const ResGlyphs = preload("res_glyphs.gd")

const INK := Color("f2dcae")
const RED := Color("ff5a48")
const GREY := Color("6b6152")
const OUTLINE := Color("120c06")
const LEGEND := "Green = food, blue crystal = minerals, gold = supply"

static var _bold: FontVariation


## Shared bold face (embolden 0.6 over the project font).
static func bold_font() -> Font:
	if _bold == null:
		_bold = FontVariation.new()
		var theme := ThemeDB.get_project_theme()
		_bold.base_font = theme.default_font if theme != null and theme.default_font != null else ThemeDB.fallback_font
		_bold.variation_embolden = 0.6
	return _bold


## [{kind, text, mode, color}] in display order.
static func items(cost: Dictionary, opt := {}) -> Array:
	var out: Array = []
	var have: Dictionary = opt.get("have", {})
	var dim: bool = opt.get("dim", false)
	for r: String in ["food", "minerals"]:
		var n := int(cost.get(r, 0))
		if n <= 0:
			continue
		var short := not have.is_empty() and int(have.get(r, 0)) < n
		out.append(_item(r, str(n), "short" if short else ("off" if dim else "")))
	if opt.has("supply") and opt["supply"] != null:
		var s := int(opt["supply"])
		var text := "0" if s == 0 else ("-%d" % s if s > 0 else "+%d" % -s)
		out.append(_item("supply", text, "off" if s == 0 or dim else ("short" if opt.get("supply_short", false) else "")))
	if int(opt.get("gives", 0)) > 0:
		out.append(_item("supply", "+%d" % int(opt["gives"]), "off" if dim else ""))
	if float(opt.get("time", 0.0)) > 0.0:
		out.append(_item("time", "%ds" % roundi(float(opt["time"])), "off" if dim else ""))
	return out


static func _item(kind: String, text: String, mode: String) -> Dictionary:
	var c: Color = ResGlyphs.COLORS[kind]
	return {"kind": kind, "text": text, "mode": mode,
		"color": RED if mode == "short" else (GREY if mode == "off" else c)}


## A row of glyph + bold number pairs; empty row (no children) when free.
static func make(cost: Dictionary, opt := {}) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "CostRow"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 3)
	fill(row, cost, opt)
	return row


## Replaces the row's children (reuse one row in panels that refresh).
static func fill(row: HBoxContainer, cost: Dictionary, opt := {}) -> void:
	for c in row.get_children():
		row.remove_child(c)
		c.queue_free()
	var px: int = opt.get("px", 18)
	var first := true
	for it: Dictionary in items(cost, opt):
		if not first:
			var gap := Control.new()
			gap.custom_minimum_size.x = maxf(4.0, px * 0.4)
			row.add_child(gap)
		first = false
		var icon := ResGlyphs.make(it["kind"], px, it["mode"])
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(icon)
		var l := Label.new()
		style_label(l, it["color"], opt.get("font", roundi(px * 0.8)))
		l.text = it["text"]
		row.add_child(l)


## Bold font, colour and a 2 px dark outline on any Label.
static func style_label(l: Label, color: Color, font_size: int) -> void:
	l.add_theme_font_override("font", bold_font())
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", OUTLINE)
	l.add_theme_constant_override("outline_size", 2 if font_size < 20 else 3)


## Sets text and the bold style in one call (panels with live numbers).
static func bold_label(l: Label, text: String, color := INK) -> void:
	if l.get_theme_font("font") != bold_font():
		style_label(l, color, l.get_theme_font_size("font_size"))
	l.text = text


## Paints the row centred in `rect` (glyph height = rect height).
static func draw_row(ci: CanvasItem, rect: Rect2, cost: Dictionary, opt := {}) -> void:
	var list := items(cost, opt)
	if list.is_empty():
		return
	var px := rect.size.y
	var fs: int = opt.get("font", roundi(px * 0.85))
	var font := bold_font()
	var widths: Array[float] = []
	var total := 0.0
	for it: Dictionary in list:
		var w := px + 1.0 + font.get_string_size(it["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		widths.append(w)
		total += w
	total += 3.0 * (list.size() - 1)
	# Too wide for the slot: drop the gaps and shrink the glyphs a little.
	var squeeze := minf(1.0, rect.size.x / maxf(total, 1.0))
	var x := rect.position.x + maxf(0.0, (rect.size.x - total * squeeze) / 2.0)
	var base := rect.position.y + px / 2.0 + fs * 0.36
	for i in list.size():
		var it: Dictionary = list[i]
		var g := px * squeeze
		ResGlyphs.draw(ci, it["kind"], Rect2(x, rect.position.y + (px - g) / 2.0, g, g), it["mode"])
		x += g + 1.0
		ci.draw_string_outline(font, Vector2(x, base), it["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 3, OUTLINE)
		ci.draw_string(font, Vector2(x, base), it["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, it["color"])
		x += (widths[i] - px - 1.0) + 3.0 * squeeze


## One-line plain text for the same cost ("50 food  25 minerals  -2 supply").
static func plain(cost: Dictionary, opt := {}) -> String:
	var parts: Array[String] = []
	for it: Dictionary in items(cost, opt):
		parts.append(it["text"] + ("" if it["kind"] == "time" else " " + it["kind"]))
	return "  ".join(parts)
