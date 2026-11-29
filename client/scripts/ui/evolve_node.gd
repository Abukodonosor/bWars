## One node of the Evolve side panel's talent tree: the target unit's icon,
## its name, cost (top right), rank pips for ladder rungs and the experience
## bar (Hits 6/10). Ready nodes glow gold, locked ones are dimmed and say why
## in the tooltip. Drawn in _draw; configure() only stores the node data, so
## the panel can refresh it in place.
extends Button

const IconLibrary = preload("icon_library.gd")
const GraphModel = preload("res://scripts/techmap/graph_model.gd")
const ComboGuide = preload("res://scripts/techmap/combo_guide.gd")
const GameData = preload("res://sim/game_data.gd")
const Badge = preload("unit_class_badge.gd")

const SIZE := Vector2(78, 92)
const GOLD := Color("ffcf5a")
const INK := Color("f2dcae")
const DIM := Color(0.5, 0.45, 0.38)
const RES_COLORS := {"food": Color("8fe36b"), "minerals": Color("6cc6ff")}

var node: Dictionary = {}
var data: GameData
## Unit type the selection is now (before/after stats in the tooltip).
var from_type := ""


func _ready() -> void:
	custom_minimum_size = SIZE
	focus_mode = Control.FOCUS_NONE
	flat = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)


func configure(n: Dictionary, game_data: GameData, from: String) -> void:
	node = n
	data = game_data
	from_type = from
	disabled = n["state"] != "ready"
	tooltip_text = _tip()
	queue_redraw()


func _tip() -> String:
	var lines: Array[String] = [str(node["title"])]
	if node["state"] == "current":
		lines.append("Current form")
	else:
		lines.append("At: %s   Cost: %s   %ds" % [node["building"], GraphModel.cost_text(node["cost"]),
			GraphModel.seconds(int(node.get("ticks", 0)))])
		if not str(node["needs"]).is_empty():
			lines.append("Needs: %s" % node["needs"])
		for r: Dictionary in node["rows"]:
			lines.append("%s %d/%d" % [r["label"], r["have"], r["need"]])
	var to: GameData.UnitDef = data.units.get(str(node["to"]))
	var before: GameData.UnitDef = data.units.get(from_type)
	if to != null and before != null and node["state"] != "current":
		lines.append("\nNow:   " + GraphModel.unit_stats(before).replace("\n", "  "))
		lines.append("After: " + GraphModel.unit_stats(to).replace("\n", "  "))
	var combos := ComboGuide.works_with(str(node["to"]), _unit_name)
	if not combos.is_empty():
		lines.append("\n" + combos)
	if node["state"] == "ready":
		lines.append("\nClick: evolve at the nearest %s.  Shift+click: queue." % node["building"])
	elif not str(node["why"]).is_empty():
		lines.append("\nLocked: %s" % node["why"])
	return "\n".join(lines)


func _draw() -> void:
	if node.is_empty():
		return
	var state: String = node["state"]
	var lit := state == "ready" or state == "current"
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.1, 0.08, 0.05, 0.95) if lit else Color(0.07, 0.07, 0.07, 0.85)
	bg.border_color = GOLD if state == "ready" else (Color("6fdc6f") if state == "current" else Color(0.3, 0.27, 0.22))
	bg.set_border_width_all(2 if lit else 1)
	bg.set_corner_radius_all(6)
	if state == "ready":
		bg.shadow_color = Color(GOLD, 0.55 if is_hovered() else 0.35)
		bg.shadow_size = 6
	draw_style_box(bg, Rect2(Vector2.ZERO, size))
	var side := 46.0
	var tex := IconLibrary.icon_sized(str(node["to"]), "", "normal" if lit else "disabled", int(side)) \
		if IconLibrary.has_icon(str(node["to"])) else null
	var at := Vector2((size.x - side) / 2.0, 6)
	if tex != null:
		draw_texture_rect(tex, Rect2(at, Vector2(side, side)), false, Color.WHITE if lit else Color(1, 1, 1, 0.45))
	else:
		draw_circle(at + Vector2(side, side) / 2.0, side / 2.0, Color(0, 0, 0, 0.4))
	Badge.draw(self, Rect2(at, Vector2(side, side)), Badge.classify(data, str(node["to"])), 5.0, 1.0)
	var font := get_theme_default_font()
	var col := INK if lit else DIM
	draw_string(font, Vector2(2, 66), str(node["title"]), HORIZONTAL_ALIGNMENT_CENTER, size.x - 4, 11, col)
	var cy := 13.0
	for r: String in ["food", "minerals"]:
		if int(node["cost"].get(r, 0)) > 0:
			draw_string(font, Vector2(0, cy), str(node["cost"][r]), HORIZONTAL_ALIGNMENT_RIGHT, size.x - 4, 11,
				RES_COLORS[r] if lit else DIM)
			cy += 11.0
	_draw_pips(int(node["rank"]), int(node["max_rank"]), col)
	_draw_bar(node["rows"])


func _draw_pips(rank: int, top: int, col: Color) -> void:
	if top <= 0:
		return
	var w := 7.0
	var x0 := (size.x - top * (w + 3.0)) / 2.0
	for i in top:
		var r := Rect2(x0 + i * (w + 3.0), 72, w, 5)
		draw_rect(r, GOLD if i < rank else Color(0, 0, 0, 0.5))
		draw_rect(r, col, false, 1.0)


func _draw_bar(rows: Array) -> void:
	if rows.is_empty():
		return
	var r: Dictionary = rows[0]
	var frac := clampf(float(r["have"]) / maxf(float(r["need"]), 1.0), 0.0, 1.0)
	var box := Rect2(6, size.y - 10, size.x - 12, 5)
	draw_rect(box, Color(0, 0, 0, 0.6))
	draw_rect(Rect2(box.position, Vector2(box.size.x * frac, box.size.y)), GOLD if frac >= 1.0 else Color("e8a33a"))


func _unit_name(id: String) -> String:
	var u: GameData.UnitDef = data.units.get(id)
	return u.name if u != null else id
