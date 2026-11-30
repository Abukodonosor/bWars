## The match HUD's signals (game_build.gd): minimap, tiles, subgroup tab,
## hero panel, spell bar, idle workers and input modes, each to the game
## code that answers it. Split out of game_build.gd to keep it short.
extends RefCounted

const Game = preload("res://scripts/game.gd")
const AbilityOrders = preload("res://scripts/ability_orders.gd")
const MatchReport = preload("res://scripts/match_report.gd")


## `on_ability`: a spell slot or its hotkey (game_build._on_ability_pressed).
static func wire(g: Node3D, on_ability: Callable) -> void:
	g.hud.tile_clicked.connect(g.game_picking._on_tile_clicked)
	var tab := preload("res://scripts/ui/subgroup_tab.gd").new()
	tab.selection = g.selection
	tab.hud = g.hud
	g.add_child(tab)
	g.hud.minimap_ground_clicked.connect(g.game_picking._on_minimap_clicked)
	g.hud.minimap_focus_requested.connect(func(p: Vector3) -> void: g.camera_rig.focus(p))
	g.hud.base_requested.connect(func(id: int) -> void: g.game_orders._select_hero(id, true))
	g.hud.ability_bar.cast_pressed.connect(on_ability)
	g.hud.ability_bar.learn_pressed.connect(func(ab: String) -> void:
		g.game_orders._issue(AbilityOrders.learn(g.world, Game.LOCAL_PLAYER, g.hud.ability_bar.shown_unit(), ab)))
	g.hud.ability_bar.autocast_pressed.connect(func(ab: String) -> void:
		g.game_orders._issue(AbilityOrders.toggle_autocast(g.world, Game.LOCAL_PLAYER, g.selection.active_ids(), ab)))
	g.hud.hero_panel.hero_selected.connect(func(id: int, _double: bool) -> void: g.game_orders._select_hero(id, true))
	g.input_mode.changed.connect(g.game_orders._on_mode_changed)
	g.hud.idle_button.select_next.connect(g.game_frame.select_next_idle_worker)
	g.hud.idle_button.select_all.connect(g.game_frame.select_all_idle_workers)
	g.hud.hero_panel.revive_requested.connect(func(t: String) -> void:
		var cmds := AbilityOrders.revive(g.world, Game.LOCAL_PLAYER, t)
		if cmds.is_empty():
			g.hud.show_message("Build an altar to revive your hero")
		g.game_orders._issue(cmds))


## The start-of-match message (map and sides, or why the demo base came up),
## the console line with every applied option and the top-left banner.
static func announce(g: Node3D, map_error: String, data_source: String) -> void:
	if not map_error.is_empty():
		g.hud.show_message("Map failed, playing the demo base: %s" % map_error, 8.0)
	elif g.map != null:
		g.hud.show_message("%s: %s vs %s%s" % [g.map.name, str(g.opts["you"]).capitalize(), str(g.opts["ai"]).capitalize(),
			"" if g.ai != null else " (no AI)"], 5.0)
	else:
		g.hud.show_message("Demo base (data: %s)" % data_source, 4.0)
	# One console line with every applied option, and the top-left banner.
	print(MatchReport.line(g))
	MatchReport.show_banner(g.hud, MatchReport.banner_text(g))
