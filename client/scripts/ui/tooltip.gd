## WC3-style tooltips: the name with its hotkey in gold, a bold cost row
## (cost_row.gd: food, minerals, supply, time), drop-off / supply badges
## (res_badges.gd), then the description and details, and a red line saying why the action is unavailable. Widgets keep a `tip`
## Dictionary and return build(tip) from _make_custom_tooltip; plain() gives
## the same content as text (tooltip_text must be non-empty for Godot to show
## a tooltip, and tests read it).
##
## tip = {"title": String, "key": String, "cost": {resource: n}, "supply": n,
##        "time": seconds, "lines": [String], "why": String,
##        optional "have": player resources (red when short), "gives": supply
##        given, "dropoff": bool, "legend": bool (resource colour footer)}
extends RefCounted

const CostRow = preload("cost_row.gd")
const ResBadges = preload("res_badges.gd")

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
	var costs := CostRow.make(tip.get("cost", {}), row_opt(tip, 18))
	if costs.get_child_count() > 0:
		col.add_child(costs)
	ResBadges.tooltip_badges(col, tip)
	preload("hero_role_badge.gd").tooltip_rows(col, tip)
	for l in tip.get("lines", []):
		col.add_child(_line(str(l), MUTED if str(l).begins_with("Hotkey") else INK))
	if not str(tip.get("why", "")).is_empty():
		col.add_child(_line(str(tip["why"]), RED))
	if tip.get("legend", false):
		col.add_child(_line(CostRow.LEGEND, MUTED))
	return panel


## CostRow options for a tip (supply only when the tip names it; red when
## the tip's `have` cannot pay or the reason is a full supply).
static func row_opt(tip: Dictionary, px: int) -> Dictionary:
	return {"px": px, "font": px - 3, "have": tip.get("have", {}), "supply": tip.get("supply"),
		"gives": tip.get("gives", 0), "time": tip.get("time", 0.0),
		"supply_short": str(tip.get("why", "")).to_lower().contains("supply")}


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
