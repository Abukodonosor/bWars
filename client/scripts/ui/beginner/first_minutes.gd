## "First minutes" checklist (top right, under the resources): the opening
## goals in order, each ticked by itself from what the sim reports (units
## trained, resources deposited, buildings finished, the hero summoned), and
## a pulsing gold ring on the command card button that does the next goal
## when that button is on the card. Shown in the player's first match, or
## always / never (Options > Game, beginner_settings.gd).
extends PanelContainer

const Entity = preload("res://sim/entity.gd")
const GameData = preload("res://sim/game_data.gd")
const BuildingRoles = preload("res://scripts/ui/building_roles.gd")
const Settings = preload("beginner_settings.gd")

const GOLD := Color("ffcf5a")
const DONE := Color("7ddc4a")
## [id, text]; the checks are in _done().
const GOALS := [["workers", "Train workers"], ["gather", "Gather food and minerals"],
	["house", "Build a house before supply is full"], ["production", "Build a production building"],
	["hero", "Summon your hero at the base"], ["t2", "Upgrade the base to T2"],
	["expand", "Take an expansion"]]

var g: Node
var done := {}
var _rows := {}
var _start := {}
var _t := 0.0
var _pulse := 0.0
var _ring: Control


## Adds the checklist when this match should show it (counts the match).
static func attach(game: Node, force := false) -> Control:
	if not Settings.allowed(game) and not force:
		return null
	var on := force or Settings.checklist_on()
	Settings.count_match()
	if not on:
		return null
	var c := new()
	c.g = game
	game.hud.get_node("Root").add_child(c)
	return c


func _ready() -> void:
	name = "FirstMinutes"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 8)
	offset_top = 60
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.035, 0.02, 0.85)
	sb.border_color = Color(GOLD, 0.6)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(5)
	sb.set_content_margin_all(8)
	add_theme_stylebox_override("panel", sb)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	add_child(box)
	var title := Label.new()
	title.text = "First minutes"
	title.add_theme_color_override("font_color", GOLD)
	title.add_theme_font_size_override("font_size", 15)
	box.add_child(title)
	for goal: Array in GOALS:
		var l := Label.new()
		l.add_theme_font_size_override("font_size", 13)
		box.add_child(l)
		_rows[goal[0]] = l
	_start = _counts()
	_ring = Control.new()
	_ring.name = "GoalRing"
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ring.draw.connect(_draw_ring)
	g.hud.get_node("Root").add_child.call_deferred(_ring)
	_refresh_rows()


## Counts of the local player's things the goals compare with the start.
func _counts() -> Dictionary:
	var w = g.world
	var out := {"workers": 0, "house": 0, "production": 0, "t2": 0, "bases": 0, "hero": 0}
	for e: Entity in w.entities():
		if not e.alive or e.owner != g.LOCAL_PLAYER:
			continue
		if e.kind == Entity.Kind.UNIT:
			var d: GameData.UnitDef = w.data.units[e.type_id]
			if d.has_tag("builder") or d.gather_amount > 0:
				out["workers"] += 1
			if w.heroes.record_of(e) != null:
				out["hero"] += 1
		elif e.kind == Entity.Kind.BUILDING and not e.constructing:
			var b: GameData.BuildingDef = w.data.buildings[e.type_id]
			var role := BuildingRoles.role_of(w.data, b)
			out["house"] += 1 if role == "supply" else 0
			out["production"] += 1 if role in ["production", "mutation", "hero"] else 0
			out["t2"] += 1 if b.base_tier >= 2 else 0
			out["bases"] += 1 if b.base_tier >= 1 else 0
	return out


func _done(id: String, now: Dictionary) -> bool:
	match id:
		"workers":
			return now["workers"] > _start["workers"]
		"gather":
			return int(g.stats.get("gathered", 0)) > 0
		"house":
			return now["house"] > _start["house"]
		"production":
			return now["production"] > _start["production"]
		"hero":
			return now["hero"] > 0
		"t2":
			return now["t2"] > 0
		"expand":
			return now["bases"] > _start["bases"]
	return false


func next_goal() -> String:
	for goal: Array in GOALS:
		if not done.has(goal[0]):
			return goal[0]
	return ""


func _process(delta: float) -> void:
	_pulse += delta
	_ring.queue_redraw()
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.5
	var now := _counts()
	for goal: Array in GOALS:
		if not done.has(goal[0]) and _done(goal[0], now):
			done[goal[0]] = true
	_refresh_rows()
	if next_goal().is_empty():
		modulate.a = maxf(0.0, modulate.a - 0.25)
		visible = modulate.a > 0.0


func _refresh_rows() -> void:
	var nxt := next_goal()
	for goal: Array in GOALS:
		var l: Label = _rows[goal[0]]
		var ok := done.has(goal[0])
		l.text = ("✓ " if ok else ("▸ " if goal[0] == nxt else "○ ")) + goal[1]
		l.add_theme_color_override("font_color", DONE if ok else (GOLD if goal[0] == nxt else Color("c9b48a")))


## The visible card button that does `goal`, or null.
func button_for(goal: String) -> Control:
	var w = g.world
	for b in g.hud.command_card._buttons:
		if not b.visible or b.action.is_empty():
			continue
		match goal:
			"workers":
				if b.action == "train" and w.data.units.has(b.arg) and w.data.units[b.arg].has_tag("builder"):
					return b
			"gather":
				if b.action == "gather":
					return b
			"hero":
				if b.action == "hero_page" or (b.action == "train" and w.data.heroes.has(b.arg)):
					return b
			"t2":
				if b.action == "base_upgrade":
					return b
			"house", "production", "expand":
				if b.action == "build" and _builds_for(goal, w.data.buildings.get(b.arg)):
					return b
				if b.action == "build_page":
					return b
	return null


func _builds_for(goal: String, b: GameData.BuildingDef) -> bool:
	if b == null:
		return false
	var role := BuildingRoles.role_of(g.world.data, b)
	match goal:
		"house":
			return role == "supply"
		"production":
			return role in ["production", "mutation"]
	return b.base_tier == 1


func _draw_ring() -> void:
	if not visible:
		return
	var b := button_for(next_goal())
	if b == null:
		return
	var r := b.get_global_rect().grow(3.0 + 2.0 * sin(_pulse * 5.0))
	var a := 0.55 + 0.45 * sin(_pulse * 5.0)
	_ring.draw_rect(r, Color(GOLD, a), false, 3.0)
