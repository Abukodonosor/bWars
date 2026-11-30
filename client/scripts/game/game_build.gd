## Scene setup for game.gd (its _ready): selection, views, effects, fog,
## HUD wiring, evolution screens, ability input and the sandbox UI.
extends RefCounted

const Game = preload("res://scripts/game.gd")
const GameData = preload("res://sim/game_data.gd")
const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Selection = preload("res://scripts/selection.gd")
const GameActions = preload("res://scripts/game_actions.gd")
const PlacementGhost = preload("res://scripts/placement_ghost.gd")
const OrderLines = preload("res://scripts/order_lines.gd")
const CombatFx = preload("res://scripts/combat_fx.gd")
const VfxManager = preload("res://scripts/vfx/vfx_manager.gd")
const VfxQuality = preload("res://scripts/vfx/vfx_quality.gd")
const SkyCycle = preload("res://scripts/daynight/sky_cycle.gd")
const MapTheme = preload("res://scripts/map_theme/theme_apply.gd")
const CollisionOverlay = preload("res://scripts/collision_overlay.gd")
const AbilityInput = preload("res://scripts/ability_input.gd")
const AbilityOrders = preload("res://scripts/ability_orders.gd")
const MapData = preload("res://sim/map_data.gd")
const MatchRulesView = preload("res://scripts/match_rules_view.gd")
const MatchReport = preload("res://scripts/match_report.gd")
const PauseMenu = preload("res://scripts/ui/pause_menu.gd")
const Settings = preload("res://scripts/settings.gd")
const HoverFeedback = preload("res://scripts/hover_feedback.gd")
const TargetRings = preload("res://scripts/target_rings.gd")
const FogView = preload("res://scripts/fog/fog_view.gd")
const InputMode = preload("res://scripts/ui/input_mode.gd")
const MinimapTerrain = preload("res://editor/map/minimap.gd")
const LobbyGame = preload("res://scripts/lobby_game.gd")
const PlayerList = preload("res://scripts/ui/lobby/player_list_panel.gd")
const Bot = preload("res://sim/ai/bot.gd")
const GameSpeed = preload("res://sim/game_speed.gd")

## The match (game.gd).
var g: Node3D

var collision_overlay: Node3D:
	get: return g.collision_overlay
	set(value): g.collision_overlay = value
var world: World:
	get: return g.world
var selection: Selection:
	get: return g.selection
	set(value): g.selection = value
var opts: Dictionary:
	get: return g.opts
var map: MapData:
	get: return g.map
var ai: Bot:
	get: return g.ai
var lobby: Array:
	get: return g.lobby
var input_mode: InputMode:
	get: return g.input_mode
var species: Array[String]:
	get: return g.species
var _settings: RefCounted:
	get: return g._settings
	set(value): g._settings = value
var _node_kinds: Dictionary:
	get: return g.game_frame._node_kinds
	set(value): g.game_frame._node_kinds = value
var hover: Node3D:
	get: return g.hover
	set(value): g.hover = value
var target_rings: Node3D:
	get: return g.target_rings
	set(value): g.target_rings = value
var _creep_levels: Dictionary:
	get: return g._creep_levels
var actions: GameActions:
	get: return g.actions
var _data_source: String:
	get: return g.game_start._data_source
	set(value): g.game_start._data_source = value
var camera_rig: Node3D:
	get: return g.camera_rig
var views: Node3D:
	get: return g.views
var hud: CanvasLayer:
	get: return g.hud
var ghost: Node3D:
	get: return g.ghost
	set(value): g.ghost = value
var order_lines: MeshInstance3D:
	get: return g.order_lines
	set(value): g.order_lines = value
var combat_fx: Node3D:
	get: return g.combat_fx
	set(value): g.combat_fx = value
var vfx: VfxManager:
	get: return g.vfx
	set(value): g.vfx = value
var sky_cycle: SkyCycle:
	get: return g.sky_cycle
	set(value): g.sky_cycle = value
var ability_input: AbilityInput:
	get: return g.ability_input
	set(value): g.ability_input = value
var fog: FogView:
	get: return g.fog
var pause_menu: Control:
	get: return g.pause_menu
	set(value): g.pause_menu = value


func _init(game: Node3D) -> void:
	g = game


func build() -> void:
	g.game_start._parse_args()
	var speed := Settings.load_speed() if str(opts["speed"]).is_empty() else GameSpeed.from_name(str(opts["speed"]))
	g.set_game_speed(speed, false)
	var data: GameData = g.game_start._load_data()
	var start_focus := Vector3(Game.BASES[Game.LOCAL_PLAYER].x, 0, Game.BASES[Game.LOCAL_PLAYER].y)
	var map_path: String = g.game_start._map_path()
	var map_error := ""
	if not map_path.is_empty():
		map_error = g.game_start._setup_map_match(data, map_path)
		if map_error.is_empty():
			start_focus = g.game_start._map_focus()
	if map_path.is_empty() or not map_error.is_empty():
		g.game_demo._setup_demo_world(data)
	selection = Selection.new(world, Game.LOCAL_PLAYER)
	selection.changed.connect(g.game_picking._on_selection_changed)
	views.world = world
	views.local_player = Game.LOCAL_PLAYER
	g.game_ui._setup_fog()
	ghost = PlacementGhost.new()
	g.add_child(ghost)
	order_lines = OrderLines.new()
	order_lines.world = world
	order_lines.views = views
	g.add_child(order_lines)
	combat_fx = CombatFx.new()
	combat_fx.world = world
	combat_fx.views = views
	g.add_child(combat_fx)
	sky_cycle = SkyCycle.new()
	sky_cycle.name = "SkyCycle"
	g.add_child(sky_cycle)
	sky_cycle.setup(g, camera_rig)
	vfx = VfxManager.new()
	vfx.world = world
	vfx.views = views
	vfx.camera = camera_rig.camera
	vfx.tier = VfxQuality.load_tier()
	# combat_fx owns combat projectiles, impacts and death splashes; vfx adds
	# spells, buffs, heals and hero moments. Fog hides effects on unseen units.
	vfx.combat_projectiles = false
	vfx.death_puffs = false
	vfx.shows = func(e: Entity) -> bool: return fog == null or fog.shows(e)
	vfx.point_shown = func(p: Vector2i) -> bool: return g.game_ui._vfx_point_shown(p)
	g.add_child(vfx)
	# F9: sim collision shapes (debug).
	var overlay := CollisionOverlay.new()
	overlay.world = world
	overlay.views = views
	g.add_child(overlay)
	collision_overlay = overlay
	# Ctrl+F9: paths, slots and blocked cells of the selection (debug).
	var paths := preload("res://scripts/debug/path_overlay.gd").new()
	paths.name = "PathOverlay"
	paths.world = world
	paths.selection = selection
	g.add_child(paths)
	_setup_abilities()
	for e in world.entities():
		if e.kind == Entity.Kind.RESOURCE:
			_node_kinds[e.id] = e.resource_kind
	target_rings = TargetRings.new()
	target_rings.name = "TargetRings"
	target_rings.world = world
	target_rings.views = views
	g.add_child(target_rings)
	hover = HoverFeedback.new()
	hover.name = "HoverFeedback"
	hover.world = world
	hover.views = views
	hover.local_player = Game.LOCAL_PLAYER
	hover.creep_levels = _creep_levels
	g.add_child(hover)
	_settings = Settings.load_settings()
	camera_rig.apply_settings(_settings)
	hud.setup(world, Game.LOCAL_PLAYER, views, camera_rig)
	MatchRulesView.decorate_hud(hud, world.rules)
	PlayerList.attach(hud, world, Game.LOCAL_PLAYER, LobbyGame.names(lobby))
	# Focus lands in the middle of the ground left visible between the HUD bars.
	camera_rig.focus_anchor = Vector2(0.5, hud.free_view_center_y())
	camera_rig.focus(start_focus)
	if map != null:
		hud.minimap.terrain = ImageTexture.create_from_image(MinimapTerrain.terrain_image(map))
	g.game_ui._setup_fog_button()
	if map != null:
		MapTheme.apply(g, map)
	hud.command_card.species = species[Game.LOCAL_PLAYER]
	hud.selection_panel.species = species[Game.LOCAL_PLAYER]
	g.game_ui._setup_evolution()
	hud.action_pressed.connect(g._on_card_action)
	hud.command_card.denied.connect(hud.show_error)
	g.match_end.setup()
	pause_menu = PauseMenu.new()
	hud.get_node("Root").add_child(pause_menu)
	pause_menu.surrender_requested.connect(g.match_end.surrender)
	pause_menu.find_child("Surrender", true, false).visible = not world.sandbox
	preload("res://scripts/ui/tuning_live_panel.gd").attach(g)   # F6, sandbox and vs-bot only
	for w in ["follow_lines", "card_cancel", "queue_row", "dashboard_extras", "tab_hint", "build_tabs_bar",
			"beginner/first_minutes", "beginner/hints", "beginner/controls_card"]:   # HUD widgets, own files
		load("res://scripts/ui/%s.gd" % w).attach(g)
	pause_menu.toggled.connect(func(_open: bool) -> void: g._update_mouse_mode())
	# The top-bar Menu button and Esc open the same game menu (Quit to menu is in it).
	hud.menu_pressed.connect(func() -> void: pause_menu.open())
	pause_menu.help_requested.connect(func() -> void: hud.help_panel.open_panel())
	g._update_mouse_mode()
	hud.tile_clicked.connect(g.game_picking._on_tile_clicked)
	var tab := preload("res://scripts/ui/subgroup_tab.gd").new()
	tab.selection = selection
	tab.hud = hud
	g.add_child(tab)
	hud.minimap_ground_clicked.connect(g.game_picking._on_minimap_clicked)
	hud.minimap_focus_requested.connect(func(p: Vector3) -> void: camera_rig.focus(p))
	hud.base_requested.connect(func(id: int) -> void: g.game_orders._select_hero(id, true))
	hud.ability_bar.cast_pressed.connect(_on_ability_pressed)
	hud.ability_bar.learn_pressed.connect(func(ab: String) -> void:
		g.game_orders._issue(AbilityOrders.learn(world, Game.LOCAL_PLAYER, hud.ability_bar.shown_unit(), ab)))
	hud.ability_bar.autocast_pressed.connect(func(ab: String) -> void:
		g.game_orders._issue(AbilityOrders.toggle_autocast(world, Game.LOCAL_PLAYER, selection.active_ids(), ab)))
	hud.hero_panel.hero_selected.connect(func(id: int, _double: bool) -> void: g.game_orders._select_hero(id, true))
	input_mode.changed.connect(g.game_orders._on_mode_changed)
	hud.idle_button.select_next.connect(g.game_frame.select_next_idle_worker)
	hud.idle_button.select_all.connect(g.game_frame.select_all_idle_workers)
	hud.hero_panel.revive_requested.connect(func(t: String) -> void:
		var cmds := AbilityOrders.revive(world, Game.LOCAL_PLAYER, t)
		if cmds.is_empty():
			hud.show_message("Build an altar to revive your hero")
		g.game_orders._issue(cmds))
	if not map_error.is_empty():
		hud.show_message("Map failed, playing the demo base: %s" % map_error, 8.0)
	elif map != null:
		hud.show_message("%s: %s vs %s%s" % [map.name, str(opts["you"]).capitalize(), str(opts["ai"]).capitalize(),
			"" if ai != null else " (no AI)"], 5.0)
	else:
		hud.show_message("Demo base (data: %s)" % _data_source, 4.0)
	# One console line with every applied option, and the top-left banner.
	print(MatchReport.line(g))
	MatchReport.show_banner(hud, MatchReport.banner_text(g))
	if world.sandbox:
		g.game_ui._setup_sandbox_ui()
	g.game_picking._on_selection_changed()


func _setup_abilities() -> void:
	ability_input = AbilityInput.new()
	ability_input.name = "AbilityInput"
	ability_input.world = world
	ability_input.views = views
	ability_input.local_player = Game.LOCAL_PLAYER
	ability_input.smart_cast = bool(opts["smartcast"])
	ability_input.pick_entity = g.game_picking._entity_at
	ability_input.pick_ground = func(p: Vector2) -> Variant: return camera_rig.screen_to_ground(p)
	g.add_child(ability_input)


## Bar slot or hotkey: no-target abilities and toggles go out at once, the
## rest arm targeting (or cast at the cursor with --smartcast).
## Spell slot pressed or its hotkey (ability_bar emits cast_pressed for both).
func _on_ability_pressed(ability_id: String) -> void:
	actions.enter_ability_target(ability_id)
