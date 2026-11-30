## End panel stats: one row per MatchStats column (Trained, Killed, Lost,
## Built, Destroyed, Hero lv, ...), one column per player (allies grouped by
## team, the local player's team first), so it stays narrow with any number
## of stats. Winners carry a gold star; names use the player colours.
extends GridContainer

const Style = preload("res://scripts/ui/menu_style.gd")
const MatchStats = preload("res://scripts/match_stats.gd")
const EntityViews = preload("res://scripts/entity_views.gd")
const Teams = preload("res://sim/teams.gd")


var _w := 120.0


## Built in _init so it works before (or without) entering the tree.
func _init() -> void:
	name = "StatsTable"
	add_theme_constant_override("h_separation", 18)
	add_theme_constant_override("v_separation", 2)


## stats: MatchStats; players: ids to list; names: player -> display name;
## winners: player ids that won.
func fill(world, stats: MatchStats, players: Array[int], names: Dictionary, winners: Array, local: int) -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	var ordered := players.duplicate()
	var my_team := Teams.team(world, local) if world != null else 0
	ordered.sort_custom(func(a: int, b: int) -> bool:
		var ta := Teams.team(world, a) if world != null else a
		var tb := Teams.team(world, b) if world != null else b
		if (ta == my_team) != (tb == my_team):
			return ta == my_team
		return ta < tb if ta != tb else a < b)
	columns = ordered.size() + 1
	# Narrower cells for many players, so the table fits the panel's width.
	_w = clampf((640.0 - 18.0 * ordered.size()) / columns, 64.0, 120.0)
	_cell("", Style.MUTED, false)
	for p: int in ordered:
		var star := "★ " if winners.has(p) else ""
		_cell(star + str(names.get(p, "Player %d" % (p + 1))), EntityViews.player_color(p), true)
	for col: Array in MatchStats.COLUMNS:
		_cell(col[1], Style.MUTED, false)
		for p: int in ordered:
			_cell(str(int(stats.row(p).get(col[0], 0))), Style.GOLD if p == local else Style.TEXT, true)


func _cell(t: String, col: Color, right: bool) -> void:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", 15)
	l.custom_minimum_size.x = _w
	l.add_theme_color_override("font_color", col)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if right else HORIZONTAL_ALIGNMENT_LEFT
	add_child(l)
