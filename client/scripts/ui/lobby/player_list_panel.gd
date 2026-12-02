## In-match player list: shown while Tab is held (a press still cycles the
## selection subgroup in game.gd; this panel only watches the key). One row
## per player: colour, name, team, units, and resources for you and your
## allies (enemy economies stay hidden). Scales to 8 players.
extends PanelContainer

const Entity = preload("res://sim/entity.gd")
const EntityViews = preload("res://scripts/entity_views.gd")
const Relation = preload("res://scripts/ui/lobby/relation_colors.gd")
const Teams = preload("res://sim/teams.gd")

const REFRESH := 0.5

var world
var local_player := 0
var names: Array[String] = []
var _grid: GridContainer
var _t := 0.0


## Adds the panel to the HUD's root (top centre). `player_names` may be
## empty (1v1): rows then read "Player N".
static func attach(hud: Node, w, local: int, player_names: Array[String]) -> Control:
	var p := new()
	p.name = "PlayerList"
	p.world = w
	p.local_player = local
	p.names = player_names
	var root: Node = hud.get_node_or_null("Root")
	(root if root != null else hud).add_child(p)
	return p


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 64)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.035, 0.02, 0.9)
	sb.border_color = Color("c9a24a")
	sb.set_border_width_all(2)
	sb.set_content_margin_all(10)
	add_theme_stylebox_override("panel", sb)
	_grid = GridContainer.new()
	_grid.columns = 6
	_grid.add_theme_constant_override("h_separation", 14)
	add_child(_grid)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and (event as InputEventKey).keycode == KEY_TAB and not event.is_echo():
		visible = event.is_pressed()
		if visible:
			_rebuild()


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	if _t >= REFRESH:
		_t = 0.0
		_rebuild()


func _rebuild() -> void:
	if world == null:
		return
	for c in _grid.get_children():
		c.queue_free()
	for h in ["", "Player", "Team", "Units", "Food", "Minerals"]:
		_cell(h, Color("c9a24a"))
	var units := _unit_counts()
	for p in world.players.size():
		var sw := ColorRect.new()
		sw.custom_minimum_size = Vector2(14, 14)
		sw.color = EntityViews.player_color(p)
		_grid.add_child(sw)
		var rel := Relation.relation(world, local_player, p)
		var label := names[p] if p < names.size() else "Player %d" % (p + 1)
		var out: bool = world.defeated.has(p)
		_cell(label + (" (out)" if out else ""), Relation.ring(world, local_player, p) if rel != "own" else Color.WHITE)
		var team := Teams.team(world, p)
		_cell(str(team) if team <= 4 else "-")
		_cell(str(units.get(p, 0)))
		var shown := rel == "own" or rel == "ally"
		var res: Dictionary = world.players[p]
		_cell(str(res.get("food", 0)) if shown else "?")
		_cell(str(res.get("minerals", 0)) if shown else "?")


func _cell(t: String, c := Color("f2dcae")) -> void:
	var l := Label.new()
	l.text = t
	l.add_theme_color_override("font_color", c)
	l.add_theme_font_size_override("font_size", 14)
	_grid.add_child(l)


func _unit_counts() -> Dictionary:
	var out := {}
	for e: Entity in world.entities():
		if e.alive and e.owner >= 0 and e.kind == Entity.Kind.UNIT and not e.hidden:
			out[e.owner] = int(out.get(e.owner, 0)) + 1
	return out
