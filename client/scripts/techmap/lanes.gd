## The tech map's visual language, shared by the map and the Evolve panel:
## building swim lanes (Economy, Mutation and soldier production, Towers,
## Defense, Utility) with their frame colours, and the unit class badge
## (red melee diamond, green ranged circle, blue magic star). Reads GameData
## only; never changes the graph model.
##
##   Lanes.of_building(data, "ant_spitter_mound") -> "towers"
##   Lanes.unit_class(data, "ant_soldier") -> "melee"
extends RefCounted

const GameData = preload("res://sim/game_data.gd")

## Top to bottom in the building columns.
const ORDER: Array[String] = ["economy", "production", "towers", "defense", "utility"]
const TITLES := {"economy": "Economy", "production": "Mutation and soldier production",
	"towers": "Towers", "defense": "Defense", "utility": "Utility"}
## Band labels drawn sideways (the full title is in the legend and tooltip).
const SHORT := {"economy": "Economy", "production": "Production", "towers": "Towers",
	"defense": "Defense", "utility": "Utility"}
const COLORS := {"economy": Color("c9a24a"), "production": Color("c0703a"), "towers": Color("b04a4a"),
	"defense": Color("7f8a96"), "utility": Color("6a9a7a"), "worker": Color("d8c08a"),
	"step": Color("a77bd0"), "unit": Color("8a6a2a"), "hero": Color("ffcf5a")}
const CLASS_COLORS := {"melee": Color("e0483a"), "ranged": Color("5fcf5a"), "magic": Color("4a9bff")}
## Another branch may add a shared badge script; used only when it exists
## and offers `static func class_of(id: String) -> String`.
const BADGE_SCRIPT := "res://scripts/ui/unit_class_badge.gd"

static var _badge: Script
static var _badge_checked := false


## Lane of a building id ("" for non-buildings and the capital).
static func of_building(data: GameData, id: String) -> String:
	var b: GameData.BuildingDef = data.buildings.get(id) if data != null else null
	if b == null:
		return ""
	match b.role:
		"base", "economy", "supply":
			return "economy"
		"mutation", "upgrade":
			return "production"
		"defense":
			return "towers" if b.weapon != null and b.weapon.attack_kind == GameData.ATTACK_RANGED else "defense"
	return "utility"


## Lane of every building node of a graph_model graph: {id: lane}.
static func for_graph(data: GameData, g: Dictionary) -> Dictionary:
	var out := {}
	for id: String in g["nodes"]:
		var n: Dictionary = g["nodes"][id]
		if n["kind"] == "building" and n["band"] == "building":
			out[id] = of_building(data, id)
	return out


## Frame colour of a graph node: its lane for buildings, else its band.
static func frame_color(n: Dictionary, lane: String) -> Color:
	if not lane.is_empty():
		return COLORS.get(lane, COLORS["utility"])
	return COLORS.get(str(n.get("band", "unit")), COLORS["unit"])


## "melee", "ranged", "magic" or "" (no badge: buildings, steps, workers).
static func unit_class(data: GameData, id: String) -> String:
	var hook := _hook()
	if hook != null:
		var c := str(hook.call("class_of", id))
		if CLASS_COLORS.has(c):
			return c
	var u: GameData.UnitDef = data.units.get(id) if data != null else null
	if u == null or u.has_tag(GameData.TAG_WORKER):
		return ""
	if u.attack_damage <= 0 or u.damage_type == "magic":
		return "magic"
	return "ranged" if u.attack_kind == GameData.ATTACK_RANGED else "melee"


static func _hook() -> Script:
	if not _badge_checked:
		_badge_checked = true
		if ResourceLoader.exists(BADGE_SCRIPT):
			var s := load(BADGE_SCRIPT) as Script
			if s != null and s.get_script_method_list().any(func(m: Dictionary) -> bool: return m["name"] == "class_of"):
				_badge = s
	return _badge


## Draws the class badge centred at `at` on any CanvasItem.
static func draw_badge(ci: CanvasItem, at: Vector2, cls: String, r: float = 7.0) -> void:
	if not CLASS_COLORS.has(cls):
		return
	var c: Color = CLASS_COLORS[cls]
	var ink := Color(0.04, 0.03, 0.02)
	match cls:
		"melee":
			var d := PackedVector2Array([at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r), at + Vector2(-r, 0)])
			ci.draw_colored_polygon(d, c)
			d.append(d[0])
			ci.draw_polyline(d, ink, 1.5, true)
		"ranged":
			ci.draw_circle(at, r, c)
			ci.draw_arc(at, r, 0, TAU, 16, ink, 1.5, true)
		_:
			var pts := PackedVector2Array()
			for i in 10:
				var a := -PI / 2.0 + i * TAU / 10.0
				pts.append(at + Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * 0.45))
			ci.draw_colored_polygon(pts, c)
			pts.append(pts[0])
			ci.draw_polyline(pts, ink, 1.2, true)
