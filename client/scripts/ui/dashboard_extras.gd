## Extra lines of the centre dashboard under a single selection's details,
## in the same dark chitin and gold style, at the bottom of the info column
## (nothing above them moves when they come and go):
##   unit    evolution progress bars ("Hits 6/10") for the next evolution,
##           a gold "Can evolve (E)" when one is ready, the traits it holds
##   hero    an XP bar to the next level, the hybrid form reached and an
##           Ascension badge while one is waiting
##   building  the rally route ("Rally: 3 waypoints") on a producer
extends VBoxContainer

const Entity = preload("res://sim/entity.gd")
const GameData = preload("res://sim/game_data.gd")
const EvolutionLogic = preload("evolution_logic.gd")

const GOLD := Color("ffcf5a")
const MUTED := Color("c9b48a")
const XP_BLUE := Color("8a6aff")
const BARS := 2

var g: Node
var _bars: Array[ProgressBar] = []
var _evo_note: Label
var _traits: Label
var _xp: ProgressBar
var _badges: Label
var _row1: HBoxContainer
var _row2: HBoxContainer
var _t := 0.0


static func attach(game: Node) -> Control:
	var d := new()
	d.g = game
	game.hud.selection_panel.info_column.add_child(d)
	return d


func _ready() -> void:
	name = "DashboardExtras"
	add_theme_constant_override("separation", 2)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row1 = HBoxContainer.new()
	_row1.add_theme_constant_override("separation", 6)
	add_child(_row1)
	for i in BARS:
		_bars.append(_bar(_row1, Color("e8a33a"), 110))
	_evo_note = _label(_row1, GOLD)
	_xp = _bar(self, XP_BLUE, 170)
	_row2 = HBoxContainer.new()
	_row2.add_theme_constant_override("separation", 8)
	add_child(_row2)
	_badges = _label(_row2, GOLD)
	_traits = _label(_row2, MUTED)
	visible = false


func _bar(parent: Control, col: Color, w: float) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.custom_minimum_size = Vector2(w, 13)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var fill := StyleBoxFlat.new()
	fill.bg_color = col.darkened(0.1)
	fill.set_corner_radius_all(2)
	b.add_theme_stylebox_override("fill", fill)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.03, 0.02, 0.01, 0.85)
	bg.border_color = Color(GOLD, 0.35)
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(2)
	b.add_theme_stylebox_override("background", bg)
	var l := Label.new()
	l.name = "Text"
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 10)
	l.add_theme_constant_override("outline_size", 3)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	b.add_child(l)
	parent.add_child(b)
	return b


func _label(parent: Control, col: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", col)
	l.clip_text = true
	parent.add_child(l)
	return l


static func _set_bar(b: ProgressBar, have: float, need: float, text: String) -> void:
	b.visible = true
	b.max_value = maxf(need, 1.0)
	b.value = have
	(b.get_node("Text") as Label).text = text


func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.25
	refresh()


func _single() -> Entity:
	var ids: Array[int] = g.selection.ids
	return g.world.get_entity(ids[0]) if ids.size() == 1 else null


## Fills the lines, then hides every empty one (and itself when all are):
## an empty label still takes a line, which pushed the panel past its frame.
func refresh() -> void:
	_fill()
	_row1.visible = _bars.any(func(b: ProgressBar) -> bool: return b.visible) or not _evo_note.text.is_empty()
	_row2.visible = not _badges.text.is_empty() or not _traits.text.is_empty()
	visible = visible and (_row1.visible or _row2.visible or _xp.visible)


func _fill() -> void:
	var e := _single()
	for b in _bars:
		b.visible = false
	_xp.visible = false
	_evo_note.text = ""
	_traits.text = ""
	_badges.text = ""
	visible = e != null and e.owner == g.LOCAL_PLAYER
	if not visible:
		return
	if e.kind == Entity.Kind.UNIT:
		_unit(e)
	elif e.kind == Entity.Kind.BUILDING and not e.rally_queue.is_empty():
		_traits.text = "Rally: %d waypoint%s" % [e.rally_queue.size(), "" if e.rally_queue.size() == 1 else "s"]


func _unit(e: Entity) -> void:
	var w = g.world
	var opts := EvolutionLogic.options(w, g.LOCAL_PLAYER, [e.id] as Array[int], g.species[g.LOCAL_PLAYER])
	var ready := opts.any(func(o: Dictionary) -> bool: return o["ready"])
	if ready:
		_evo_note.text = "▲ Can evolve (E)"
	else:
		for o: Dictionary in opts:
			var rows: Array = (o["rows"] as Array).filter(func(r: Dictionary) -> bool: return not r["done"])
			if rows.is_empty():
				continue
			for i in mini(rows.size(), BARS):
				_set_bar(_bars[i], rows[i]["have"], rows[i]["need"], "%s %d/%d" % [rows[i]["label"], rows[i]["have"], rows[i]["need"]])
			_evo_note.text = "→ " + str(o["short"])
			break
	if e.evolution != null and not e.evolution.traits.is_empty():
		var names: Array[String] = []
		for t: String in e.evolution.traits:
			var td = w.data.traits.get(t)
			names.append(td.name if td != null else t)
		_traits.text = "Traits: " + ", ".join(names)
	var rec = w.heroes.record_of(e)
	if rec == null:
		return
	var next: int = w.heroes.xp_to_next(rec)
	if next > 0:
		_set_bar(_xp, rec.xp, next, "Level %d  ·  XP %d / %d" % [rec.level, rec.xp, next])
	else:
		_set_bar(_xp, 1, 1, "Level %d  ·  max level" % rec.level)
	var form: Dictionary = w.heroes.form_of(rec)
	var badges: Array[String] = []
	if not form.is_empty():
		badges.append("◆ " + str(form.get("name", "Ascended")))
	var wait: String = w.heroes.waiting_form(rec)
	if not wait.is_empty():
		badges.append("⚑ " + wait)
	_badges.text = "   ".join(badges)
