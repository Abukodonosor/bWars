## Layout constants, state and the drawing helpers for evolution_tree_view.gd.
extends Control

const World = preload("res://sim/world.gd")
const GameData = preload("res://sim/game_data.gd")
const EvolutionLogic = preload("res://scripts/ui/evolution_logic.gd")

## Optional icon set (feat/icons): used when present, chips otherwise.
const ICON_LIBRARY := "res://scripts/ui/icon_library.gd"
const NODE_SIZE := Vector2(132, 46)
const GAP := Vector2(40, 54)
const MARGIN := Vector2(24, 64)
const SIDE_WIDTH := 300.0
const RING_RADIUS := 62.0

const BG := Color(0.06, 0.07, 0.08, 0.94)
const LINE := Color(0.75, 0.78, 0.82, 0.8)
const DIM := Color(0.45, 0.47, 0.5, 0.6)
const PATH := Color("ffcf5a")
const OWNED := Color("6fdc6f")
const TEXT := Color(0.92, 0.93, 0.95)
const MUTED := Color(0.62, 0.65, 0.7)

var world: World
var local_player := 0
var species := ""
## Selected unit ids (the path starts at the first one's type).
var selection: Array[int] = []
## Unit type clicked in the tree ("" = none): its path is highlighted.
var focus_unit := ""
var model: Dictionary = {}
var _rects: Dictionary = {}
var _icon_lib = null




func _draw_edge(font: Font, e: Dictionary) -> void:
	if not _rects.has(e["from"]) or not _rects.has(e["to"]):
		return
	var a: Rect2 = _rects[e["from"]]
	var b: Rect2 = _rects[e["to"]]
	var p0 := Vector2(a.get_center().x, a.end.y)
	var p1 := Vector2(b.get_center().x, b.position.y)
	var col := PATH if e["on_path"] else (LINE if String(e["why"]).is_empty() else DIM)
	draw_line(p0, p1, col, 3.0 if e["on_path"] else 2.0, true)
	var dir := (p1 - p0).normalized()
	var side := Vector2(-dir.y, dir.x) * 6.0
	draw_colored_polygon(PackedVector2Array([p1, p1 - dir * 11.0 + side, p1 - dir * 11.0 - side]), col)
	for extra: String in e.get("extra_from", []):
		if _rects.has(extra):
			var x: Rect2 = _rects[extra]
			draw_dashed_line(Vector2(x.get_center().x, x.end.y), p1, col, 1.5, 6.0)
	var mid := (p0 + p1) / 2.0
	draw_string(font, mid + Vector2(6, 4), e["label"], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)


func _draw_node(font: Font, id: String, n: Dictionary) -> void:
	var r: Rect2 = _rects[id]
	var state: String = n["state"]
	var fill := Color(0.14, 0.15, 0.17) if state != "locked" else Color(0.1, 0.1, 0.11)
	draw_rect(r, fill)
	var border := OWNED if state == "owned" else (TEXT if state == "available" else DIM)
	if n["on_path"] or n["selected"]:
		border = PATH
	draw_rect(r, border, false, 3.0 if n["on_path"] else 1.5)
	var icon_r := Rect2(r.position + Vector2(5, 5), Vector2(36, 36))
	var tex: Texture2D = null
	if _icon_lib != null:
		tex = _icon_lib.icon_sized(id, "unit", "locked" if state == "locked" else "normal", 36)
	if tex != null:
		draw_texture_rect(tex, icon_r, false)
	else:
		draw_rect(icon_r, (n["color"] as Color).darkened(0.2 if state != "locked" else 0.6))
		draw_string(font, icon_r.position + Vector2(4, 24), _initials(n["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, TEXT)
	draw_string(font, r.position + Vector2(46, 19), n["name"], HORIZONTAL_ALIGNMENT_LEFT, NODE_SIZE.x - 50, 13,
		TEXT if state != "locked" else MUTED)
	var sub := ""
	if n["owned"] > 0:
		sub = "x%d" % n["owned"]
	if n["in_production"] > 0:
		sub += ("  " if not sub.is_empty() else "") + "+%d coming" % n["in_production"]
	if state == "locked":
		sub = "locked"
	draw_string(font, r.position + Vector2(46, 37), sub, HORIZONTAL_ALIGNMENT_LEFT, NODE_SIZE.x - 50, 11,
		OWNED if n["owned"] > 0 else MUTED)


func _draw_super(font: Font) -> void:
	var r: Rect2 = _rects["__super"]
	var s: Dictionary = model["super"]
	for id: String in model["nodes"]:
		if model["nodes"][id]["row"] == (model["rows"] as Array).size() - 1:
			var a: Rect2 = _rects[id]
			draw_dashed_line(Vector2(a.get_center().x, a.end.y), Vector2(r.get_center().x, r.position.y), DIM, 1.5, 6.0)
	draw_rect(r, Color(0.2, 0.16, 0.08))
	draw_rect(r, PATH, false, 2.5)
	draw_string(font, r.position + Vector2(10, 22), "★ %s" % s["unit_name"], HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 16, 15, PATH)
	draw_string(font, r.position + Vector2(10, 42), "%s · limit %d" % [s["name"], s["cap"]], HORIZONTAL_ALIGNMENT_LEFT,
		r.size.x - 16, 11, MUTED)


## Right column: buildings with traits and element chips, set bonuses,
## hybrids, and the elemental ring.
func _draw_side(font: Font) -> void:
	var x := size.x - SIDE_WIDTH - 12.0
	var y := 70.0
	draw_string(font, Vector2(x, y), "Buildings: traits and elements", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, TEXT)
	y += 8.0
	for inf: Dictionary in model["infusions"]:
		y += 22.0
		draw_string(font, Vector2(x, y), inf["name"], HORIZONTAL_ALIGNMENT_LEFT, 150, 13, TEXT if inf["owned"] else MUTED)
		var cx := x + 154.0
		for a: Dictionary in inf["aspects"]:
			draw_rect(Rect2(cx, y - 11, 46, 14), a["color"])
			draw_string(font, Vector2(cx + 3, y), a["name"], HORIZONTAL_ALIGNMENT_LEFT, 42, 10, Color.BLACK)
			cx += 50.0
		y += 14.0
		draw_string(font, Vector2(x + 8, y), ", ".join(inf["traits"]) + ("  (fork: pick one)" if inf["fork"] else ""),
			HORIZONTAL_ALIGNMENT_LEFT, SIDE_WIDTH - 8, 11, MUTED)
	y += 26.0
	for s: Dictionary in model["sets"]:
		draw_string(font, Vector2(x, y), "%s at %d buildings" % [s["name"], s["distinct"]], HORIZONTAL_ALIGNMENT_LEFT,
			SIDE_WIDTH, 12, PATH)
		y += 16.0
	if not (model["combos"] as Array).is_empty():
		y += 6.0
		var names: Array[String] = []
		for c: Dictionary in model["combos"]:
			names.append(c["name"])
		draw_string(font, Vector2(x, y), "Hybrids: " + ", ".join(names), HORIZONTAL_ALIGNMENT_LEFT, SIDE_WIDTH, 11, MUTED)
		y += 16.0
	_draw_ring(font, Vector2(x + SIDE_WIDTH / 2.0 - 10.0, maxf(y + RING_RADIUS + 40.0, size.y - RING_RADIUS - 60.0)))


## The four elements on a ring; an arrow from each to the one it beats,
## labelled with the damage percent.
func _draw_ring(font: Font, c: Vector2) -> void:
	var ring: Dictionary = model["ring"]
	var els: Array = ring["elements"]
	if els.is_empty():
		return
	draw_string(font, c + Vector2(-RING_RADIUS - 30, -RING_RADIUS - 28), "Element ring (attacker → beats)",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 12, TEXT)
	var pos := ring_positions(els.size(), c, RING_RADIUS)
	var index := {}
	for i in els.size():
		index[els[i]["id"]] = i
	for i in els.size():
		var e: Dictionary = els[i]
		if String(e["beats"]).is_empty() or not index.has(e["beats"]):
			continue
		var a: Vector2 = pos[i]
		var b: Vector2 = pos[index[e["beats"]]]
		var dir := (b - a).normalized()
		var p0 := a + dir * 18.0
		var p1 := b - dir * 18.0
		draw_line(p0, p1, e["color"], 2.0, true)
		var side := Vector2(-dir.y, dir.x) * 5.0
		draw_colored_polygon(PackedVector2Array([p1, p1 - dir * 9.0 + side, p1 - dir * 9.0 - side]), e["color"])
		var pct: int = (ring["matrix"].get(e["id"], {}) as Dictionary).get(e["beats"], 100)
		draw_string(font, (p0 + p1) / 2.0 + side * 2.0, "%d%%" % pct, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, MUTED)
	for i in els.size():
		var e: Dictionary = els[i]
		draw_circle(pos[i], 16.0, e["color"])
		draw_string(font, pos[i] + Vector2(-24, 30), e["name"], HORIZONTAL_ALIGNMENT_CENTER, 48, 11, TEXT)


## Evenly spaced points on a circle, the first at the top.
static func ring_positions(n: int, center: Vector2, radius: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for i in n:
		var ang := -PI / 2.0 + TAU * i / maxi(n, 1)
		out.append(center + Vector2(cos(ang), sin(ang)) * radius)
	return out


static func _initials(name_: String) -> String:
	var out := ""
	for w in name_.split(" ", false):
		out += w[0]
	return out.substr(0, 2).to_upper()
