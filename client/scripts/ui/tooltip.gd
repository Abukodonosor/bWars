## WC3-style tooltips: the name with its hotkey in gold, a row of cost icons
## (minerals, food, supply, time), then the description and details, and a
## red line saying why the action is unavailable. Widgets keep a `tip`
## Dictionary and return build(tip) from _make_custom_tooltip; plain() gives
## the same content as text (tooltip_text must be non-empty for Godot to show
## a tooltip, and tests read it).
##
## tip = {"title": String, "key": String, "cost": {resource: n}, "supply": n,
##        "time": seconds, "lines": [String], "why": String}
extends RefCounted

const ResourceIcon = preload("resource_icon.gd")

const GOLD := Color("ffd34a")
const INK := Color("f2dcae")
const MUTED := Color("b89a6a")
const RED := Color("ff5a48")
const WIDTH := 320


static func plain(tip: Dictionary) -> String:
	var head: String = tip.get("title", "")
	if not str(tip.get("key", "")).is_empty():
		head += " (%s)" % tip["key"]
	var out: Array[String] = [head]
	var costs := _cost_parts(tip)
	if not costs.is_empty():
		out.append("  ".join(costs))
	for l in tip.get("lines", []):
		out.append(str(l))
	if not str(tip.get("why", "")).is_empty():
		out.append(str(tip["why"]))
	return "\n".join(out)


## Plain text tooltip (first line the title) rendered the same way.
static func from_text(text: String, key := "") -> Control:
	var lines := text.split("\n")
	var rest: Array = []
	for i in range(1, lines.size()):
		rest.append(lines[i])
	return build({"title": lines[0], "key": key, "lines": rest})


static func build(tip: Dictionary) -> Control:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.035, 0.02, 0.96)
	style.border_color = Color("8a5c21")
	style.set_border_width_all(2)
	style.set_corner_radius_all(3)
	style.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", style)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	panel.add_child(col)
	var title := RichTextLabel.new()
	title.bbcode_enabled = true
	title.fit_content = true
	title.scroll_active = false
	title.custom_minimum_size.x = WIDTH
	var t := "[b][color=#%s]%s[/color][/b]" % [INK.to_html(false), _escape(tip.get("title", ""))]
	if not str(tip.get("key", "")).is_empty():
		t += "  [color=#%s](%s)[/color]" % [GOLD.to_html(false), _escape(tip["key"])]
	title.text = t
	col.add_child(title)
	var costs := HBoxContainer.new()
	costs.add_theme_constant_override("separation", 4)
	for r: String in ["minerals", "food"]:
		if int(tip.get("cost", {}).get(r, 0)) > 0:
			_cost(costs, r, str(tip["cost"][r]))
	if int(tip.get("supply", 0)) != 0:
		_cost(costs, "supply", "%+d" % int(tip["supply"]) if int(tip["supply"]) < 0 else str(tip["supply"]))
	if float(tip.get("time", 0.0)) > 0.0:
		_cost(costs, "time", "%ds" % roundi(float(tip["time"])))
	if costs.get_child_count() > 0:
		col.add_child(costs)
	for l in tip.get("lines", []):
		col.add_child(_line(str(l), MUTED if str(l).begins_with("Hotkey") else INK))
	if not str(tip.get("why", "")).is_empty():
		col.add_child(_line(str(tip["why"]), RED))
	return panel


static func _cost(row: HBoxContainer, kind: String, text: String) -> void:
	var icon := ResourceIcon.new()
	icon.kind = kind
	icon.custom_minimum_size = Vector2(18, 18)
	row.add_child(icon)
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", INK)
	l.add_theme_font_size_override("font_size", 14)
	row.add_child(l)
	var gap := Control.new()
	gap.custom_minimum_size.x = 8
	row.add_child(gap)


static func _line(text: String, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = WIDTH
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_size_override("font_size", 13)
	return l


static func _cost_parts(tip: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for r: String in ["minerals", "food"]:
		if int(tip.get("cost", {}).get(r, 0)) > 0:
			out.append("%d %s" % [tip["cost"][r], r])
	if int(tip.get("supply", 0)) != 0:
		out.append("%d supply" % int(tip["supply"]))
	if float(tip.get("time", 0.0)) > 0.0:
		out.append("%ds" % roundi(float(tip["time"])))
	return out


static func _escape(s: String) -> String:
	return s.replace("[", "[lb]")
