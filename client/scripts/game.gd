## Match controller: owns the sim World, steps it at the fixed tick rate, and
## routes player input (world clicks, hotkeys, HUD actions) through the
## Selection model and Orders builder into sim Commands. It never writes to sim
## entities (architecture rule: the client reads state and sends Commands).
##
## Launch options (the editor's "Play from here" uses the same flags):
##   godot --path client res://scenes/main.tscn -- --map=<map.json> --you=<faction|species>
##         --ai=<faction|species> [--focus=x,y] [--sandbox] [--seed=N] [--no-ai] [--smartcast]
##         [--difficulty=practice|passive|easy|medium|hard|brutal] [--personality=balanced|rusher|turtle|macro|harasser]
##         [--bot-log]  (enemy bot decisions to user://bot_log.txt; also settings.cfg [bot] log=true)
##         [--speed=slow|normal|fast|faster]  (default: user://settings.cfg, else faster)
##         [--fog=normal|explored|off] (default: user://settings.cfg [fog] mode, else normal)
##         [--no-reveal]  (official versus: the F7 / eye toggle may not reveal the map)
##         [--mode=<mode id>] [--rules=<json partial rules block>] [--mods=<id,id>] [--spectate]
## --mode picks a game mode (data/modes, docs/MODES.md); without it the
## match plays default Rules. Mods come from user://settings.cfg unless
## --mods is given (docs/MODDING.md); match_mode.gd resolves both.
##         [--arena]  Demo / Sandbox: maps/demo_arena.json (unless --map), a sandbox
##                    World (debug commands on) and the sandbox panel (Ctrl+Shift+D)
##         [--tour]   Watch demo: plays tools/demo_script.json, Esc skips
## A species id (red_ants, yellow_ants) picks its faction plus that species'
## buildings. Player 0 is you, player 1 the AI. The start menu
## (scenes/start_menu.tscn, the project's main scene) fills `launch_args`.
## Without --map the game opens maps/twin_hollows.json in sandbox mode, or the
## built-in demo base if no map is found (--demo forces it).
extends Node3D

const DataLoader = preload("res://sim/data_loader.gd")
const GameData = preload("res://sim/game_data.gd")
const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Command = preload("res://sim/command.gd")
const Fixed = preload("res://sim/fixed.gd")
const Selection = preload("res://scripts/selection.gd")
const Orders = preload("res://scripts/orders.gd")
const OrderPaths = preload("res://scripts/order_paths.gd")
const RouteEdit = preload("res://scripts/route_edit.gd")
const EntityViews = preload("res://scripts/entity_views.gd")
const Placement = preload("res://scripts/placement.gd")
const PlacementGhost = preload("res://scripts/placement_ghost.gd")
const OrderLines = preload("res://scripts/order_lines.gd")
const CombatFx = preload("res://scripts/combat_fx.gd")
const VfxManager = preload("res://scripts/vfx/vfx_manager.gd")
const VfxQuality = preload("res://scripts/vfx/vfx_quality.gd")
const SkyCycle = preload("res://scripts/daynight/sky_cycle.gd")
const CollisionOverlay = preload("res://scripts/collision_overlay.gd")
const AbilityInput = preload("res://scripts/ability_input.gd")
const AbilityOrders = preload("res://scripts/ability_orders.gd")
const MapData = preload("res://sim/map_data.gd")
const MapSetup = preload("res://sim/map_setup.gd")
const MatchMode = preload("res://scripts/match_mode.gd")
const Settings = preload("res://scripts/settings.gd")
const ResourceInfo = preload("res://scripts/resource_info.gd")
const HoverFeedback = preload("res://scripts/hover_feedback.gd")
const TargetRings = preload("res://scripts/target_rings.gd")
const IdleWorkers = preload("res://scripts/idle_workers.gd")
const FogView = preload("res://scripts/fog/fog_view.gd")
const Vision = preload("res://sim/vision.gd")
const FogSettings = preload("res://scripts/fog/fog_settings.gd")
const FogButton = preload("res://scripts/fog/fog_button.gd")
## Seconds between "Worker idle" notices (they are a nudge, not a nag).
const IDLE_NOTICE_GAP := 10.0
const HoverInfo = preload("res://scripts/hover_info.gd")
const InputMode = preload("res://scripts/ui/input_mode.gd")
const EvolutionLogic = preload("res://scripts/ui/evolution_logic.gd")
const EvolutionTreeView = preload("res://scripts/ui/evolution_tree_view.gd")
const MinimapTerrain = preload("res://editor/map/minimap.gd")
# Map rendering and sandbox setup come from the editor (Agent E) so the
# editor's playtest and the game stay identical; both play the sim/ai bot.
const TerrainRenderer = preload("res://editor/map/terrain_renderer.gd")
const ObjectVisuals = preload("res://editor/map/object_visuals.gd")
const Playtest = preload("res://editor/playtest/playtest.gd")
const Sandbox = preload("res://sim/sandbox.gd")
const SandboxPanel = preload("res://scripts/ui/sandbox_panel.gd")
const DemoTourPlayer = preload("res://scripts/demo_tour_player.gd")
const ARENA_MAP := "../maps/demo_arena.json"
const Bot = preload("res://sim/ai/bot.gd")
const BotLogFile = preload("res://scripts/bot_log_file.gd")
const OpponentSetup = preload("res://scripts/ui/opponent_setup.gd")

const FIXTURE_DIR := "res://sim/tests/fixtures"
const DEFAULT_MAP := "../maps/twin_hollows.json"
const AI_PLAYER := 1
const MATCH_SEED := 1
const GameSpeed = preload("res://sim/game_speed.gd")
## Most sim time spent per rendered frame. If ticks take longer than this
## (a huge battle on a slow machine), game time slows down for a moment
## instead of the frame rate collapsing, like SC2 under load.
const SIM_FRAME_BUDGET_USEC := 8000
## Ticks of backlog kept when over budget; older backlog is dropped.
const MAX_BACKLOG_TICKS := 3
const LOCAL_PLAYER := 0
const MAP_HALF := 60.0
const BASES: Array[Vector2] = [Vector2(-30, -22), Vector2(30, 22)]
const RESOURCE_AMOUNT := 1500
## Drag distance (px) before a left click becomes a box select.
const DRAG_THRESHOLD := 6.0
## Second press of a group key within this time centres the camera on it.
const GROUP_DOUBLE_TAP := 0.35

## Tests set this to get the deterministic built-in base instead of a map.
static var force_demo := false
## Tests set this instead of real command-line flags (same syntax).
static var test_args: PackedStringArray = []
## The start menu's choices (same syntax); used when there are no test args.
static var launch_args: PackedStringArray = []
## Demo / Sandbox: a snapshot to replay into the next arena start (Load
## snapshot reloads the scene with it), or {} for a fresh arena.
static var pending_snapshot: Dictionary = {}

## Sandbox / tour state. sim_paused and speed_mult only change how fast real
## time feeds the sim (never what it does); ai_enabled gates the enemy AI's
## think(), whose Commands are logged like any other.
var sim_paused := false
var speed_mult := 1
var ai_enabled := true
var collision_overlay: Node3D
var sandbox_panel: SandboxPanel
var tour_player: DemoTourPlayer
## The flags this match was started with (arena restarts reuse them).
var _args: PackedStringArray = []
const MENU_SCENE := "res://scenes/start_menu.tscn"
## Screen-space slack (px) around a unit's silhouette for clicks.
const PICK_SLACK_PX := 6.0
const MOVE_COLOR := Color("4dff5e")
const ATTACK_COLOR := Color("ff4a3a")

var world: World
var selection: Selection
## Parsed launch options; see the header.
var opts := {"map": "", "you": "ants", "ai": "spiders", "focus": "", "sandbox": false,
	"seed": MATCH_SEED, "no-ai": false, "demo": false, "smartcast": false, "speed": "",
	"fog": "", "no-reveal": false,
	"mode": "", "rules": "", "mods": "",
	"difficulty": "", "personality": "balanced", "arena": false, "tour": false, "spectate": false}
## Mods and mode of this match (match_mode.gd resolve()).
var _match := {}
## Game speed (GameSpeed.Speed) and the real seconds between sim ticks. The
## sim steps at a fixed rate from an accumulator, independent of frame rate.
var game_speed: int = GameSpeed.DEFAULT
var tick_seconds := GameSpeed.tick_seconds(GameSpeed.DEFAULT)
## The loaded map, or null in demo mode.
var map: MapData
var ai: Bot
## --spectate (match setup "Two bots"): a second bot plays the local side.
var ai_self: Bot
var terrain: Node3D
## What the next left click does (ui/input_mode.gd); every button and
## hotkey sets it, Esc / right-click cancels. The names below are read-only
## views of it for the click code and tests.
var input_mode := InputMode.new()
## Card targeting waiting for a click: "" | "move" | "attack" | "patrol" |
## "gather" | "mutate" | "rally" ("" while a spell is armed: ability_input).
var targeting: String:
	get:
		var t := input_mode.targeting_name()
		return "" if t == "ability" or t == "heal" else t
## Mutation id picked on the card while targeting == "mutate".
var targeting_arg: String:
	get:
		return input_mode.arg
## Units that were selected when they walked into a building to mutate; the
## unit that comes out is selected again unless the player moved on.
var _reselect_on_exit := {}
## Building type being placed with the ghost, or "".
var placing: String:
	get:
		return input_mode.placing()
## Species per player ("" = base faction); picks species-only buildings.
var species: Array[String] = ["", ""]
## Evolution Tree screen (T) and the element picked at a fork building for
## the armed Evolve step ("" = the building's first element).
var evolution_view: EvolutionTreeView
var _mutate_aspect := ""

var _accumulator := 0.0
var _drag_start := Vector2.ZERO
## Ground point under the box's start corner: the camera may edge-scroll
## while the box is dragged, and the corner stays on the same spot.
var _drag_start_ground: Variant = null
var _dragging := false
var _settings: RefCounted
## Node id -> resource kind, for the depletion notice once a node is gone.
var _node_kinds := {}
## Hover ring, plate, context cursor, Shift details and range rings.
var hover: Node3D
## Pooled order / target rings.
var target_rings: Node3D
## Idle-worker button state: the last one picked (cycling), busy workers at
## the last check (to spot one that just finished), notice throttle.
var _idle_last := -1
var _idle_busy := {}
var _idle_check := 0.0
var _idle_notice_at := -100.0
var _idle_key_time := -1.0
## Map creep camp level per creep entity id.
var _creep_levels := {}
var _hovered: Entity = null
var _last_hover_pos := Vector2(-1, -1)
## Last pointer position from motion events (also right under --headless,
## where the viewport has no OS pointer to ask).
var _pointer := Vector2(-1, -1)
## Frame a mode was entered by a button: a world press in that same frame
## is the button's own click, not a placement.
var _mode_frame := -1
var _last_group_key := 0
var _last_group_time := -1.0
var _data_source := ""
var _restore_message := ""

@onready var camera_rig: Node3D = $CameraRig
@onready var views: Node3D = $Entities
@onready var hud: CanvasLayer = $HUD
var ghost: Node3D
var order_lines: MeshInstance3D
var combat_fx: Node3D
## Spell and event effects (scripts/vfx/, docs/VFX.md).
var vfx: VfxManager
## Sun/moon, sky, ambient, fog and night glow from the sim clock (every frame).
var sky_cycle: SkyCycle
## Ability targeting, floating text and egg visuals (ability_input.gd).
var ability_input: AbilityInput
## Fog of war (client/scripts/fog/): mask, ghosts, vision ring, eye button.
var fog: FogView
var fog_button: FogButton
## Local player's match stats for the end screen.
var stats := {"killed": 0, "lost": 0, "razed": 0}


func _ready() -> void:
	_parse_args()
	var speed := Settings.load_speed() if str(opts["speed"]).is_empty() else GameSpeed.from_name(str(opts["speed"]))
	set_game_speed(speed, false)
	var data := _load_data()
	var start_focus := Vector3(BASES[LOCAL_PLAYER].x, 0, BASES[LOCAL_PLAYER].y)
	var map_path := _map_path()
	var map_error := ""
	if not map_path.is_empty():
		map_error = _setup_map_match(data, map_path)
		if map_error.is_empty():
			start_focus = _map_focus()
	if map_path.is_empty() or not map_error.is_empty():
		_setup_demo_world(data)
	selection = Selection.new(world, LOCAL_PLAYER)
	selection.changed.connect(_on_selection_changed)
	views.world = world
	views.local_player = LOCAL_PLAYER
	_setup_fog()
	ghost = PlacementGhost.new()
	add_child(ghost)
	order_lines = OrderLines.new()
	order_lines.world = world
	order_lines.views = views
	add_child(order_lines)
	combat_fx = CombatFx.new()
	combat_fx.world = world
	combat_fx.views = views
	add_child(combat_fx)
	sky_cycle = SkyCycle.new()
	sky_cycle.name = "SkyCycle"
	add_child(sky_cycle)
	sky_cycle.setup(self, camera_rig)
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
	vfx.point_shown = func(p: Vector2i) -> bool: return _vfx_point_shown(p)
	add_child(vfx)
	# F9: sim collision shapes (debug).
	var overlay := CollisionOverlay.new()
	overlay.world = world
	overlay.views = views
	add_child(overlay)
	collision_overlay = overlay
	_setup_abilities()
	for e in world.entities():
		if e.kind == Entity.Kind.RESOURCE:
			_node_kinds[e.id] = e.resource_kind
	target_rings = TargetRings.new()
	target_rings.name = "TargetRings"
	target_rings.world = world
	target_rings.views = views
	add_child(target_rings)
	hover = HoverFeedback.new()
	hover.name = "HoverFeedback"
	hover.world = world
	hover.views = views
	hover.local_player = LOCAL_PLAYER
	hover.creep_levels = _creep_levels
	add_child(hover)
	_settings = Settings.load_settings()
	camera_rig.apply_settings(_settings)
	hud.setup(world, LOCAL_PLAYER, views, camera_rig)
	MatchMode.decorate_hud(hud, world)
	# Focus lands in the middle of the ground left visible between the HUD bars.
	camera_rig.focus_anchor = Vector2(0.5, hud.free_view_center_y())
	camera_rig.focus(start_focus)
	if map != null:
		hud.minimap.terrain = ImageTexture.create_from_image(MinimapTerrain.terrain_image(map))
	_setup_fog_button()
	hud.command_card.species = species[LOCAL_PLAYER]
	hud.selection_panel.species = species[LOCAL_PLAYER]
	_setup_evolution()
	hud.action_pressed.connect(_on_card_action)
	hud.command_card.denied.connect(hud.show_error)
	hud.end_screen.main_menu.connect(_back_to_menu)
	hud.end_screen.keep_watching.connect(_update_mouse_mode)
	_update_mouse_mode()
	hud.tile_clicked.connect(_on_tile_clicked)
	hud.minimap_ground_clicked.connect(_on_minimap_clicked)
	hud.minimap_focus_requested.connect(func(p: Vector3) -> void: camera_rig.focus(p))
	hud.ability_bar.cast_pressed.connect(_on_ability_pressed)
	hud.ability_bar.learn_pressed.connect(func(ab: String) -> void:
		_issue(AbilityOrders.learn(world, LOCAL_PLAYER, hud.ability_bar.shown_unit(), ab)))
	hud.ability_bar.autocast_pressed.connect(func(ab: String) -> void:
		_issue(AbilityOrders.toggle_autocast(world, LOCAL_PLAYER, selection.active_ids(), ab)))
	hud.hero_panel.hero_selected.connect(func(id: int, _double: bool) -> void: _select_hero(id, true))
	input_mode.changed.connect(_on_mode_changed)
	hud.idle_button.select_next.connect(select_next_idle_worker)
	hud.idle_button.select_all.connect(select_all_idle_workers)
	hud.hero_panel.revive_requested.connect(func(t: String) -> void:
		var cmds := AbilityOrders.revive(world, LOCAL_PLAYER, t)
		if cmds.is_empty():
			hud.show_message("Build an altar to revive your hero")
		_issue(cmds))
	if not map_error.is_empty():
		hud.show_message("Map failed, playing the demo base: %s" % map_error, 8.0)
	elif map != null:
		hud.show_message("%s%s: %s vs %s%s" % [
			(world.rules.mode_name + " on ") if not world.rules.mode_name.is_empty() else "", map.name, str(opts["you"]).capitalize(), str(opts["ai"]).capitalize(),
			"" if ai != null else " (no AI)"], 5.0)
	else:
		hud.show_message("Demo base (data: %s)" % _data_source, 4.0)
	if world.sandbox:
		_setup_sandbox_ui()
	_on_selection_changed()


func _parse_args() -> void:
	var args := test_args if not test_args.is_empty() else (
		launch_args if not launch_args.is_empty() else OS.get_cmdline_user_args())
	_args = args
	for a in args:
		var kv := a.trim_prefix("--").split("=", true, 1)
		var k := kv[0]
		if not opts.has(k):
			push_warning("unknown option --%s" % k)
			continue
		if kv.size() == 1:
			opts[k] = true
		elif opts[k] is int:
			opts[k] = kv[1].to_int()
		else:
			opts[k] = kv[1]
	if bool(opts["tour"]):
		# The tour script fixes map, sides and seed, and nothing else plays.
		var script := DemoTourPlayer.read_script()
		opts["map"] = _repo_path("../maps/%s.json" % str(script.get("map", "demo_arena")))
		opts["you"] = str(script.get("you", "red_ants"))
		opts["ai"] = str(script.get("ai", "spiders"))
		opts["seed"] = int(script.get("seed", MATCH_SEED))
		opts["no-ai"] = true
		opts["sandbox"] = false
		# Fog off: the tour shows both sides, and plays like its headless test
		# (a bare World has no fog).
		opts["fog"] = "off"
	elif bool(opts["arena"]):
		if str(opts["map"]).is_empty():
			opts["map"] = _repo_path(ARENA_MAP)
		if not Array(_args).any(func(a: String) -> bool: return a.begins_with("--you")):
			opts["you"] = "red_ants"
		# Both sides get their mutation buildings, as a quick skirmish does.
		opts["sandbox"] = true


static func _repo_path(rel: String) -> String:
	return ProjectSettings.globalize_path("res://").path_join(rel).simplify_path()


## The map to load, or "" for the demo base.
func _map_path() -> String:
	if force_demo or bool(opts["demo"]):
		return ""
	var path := str(opts["map"])
	if path.is_empty():
		path = ProjectSettings.globalize_path("res://").path_join(DEFAULT_MAP).simplify_path()
		if not FileAccess.file_exists(path):
			return ""
		# A plain launch is a quick skirmish: give both sides their mutation
		# buildings, as the editor's Play does by default.
		opts["sandbox"] = true
	return path


## Builds the World from an editor map. Returns "" or an error to show.
func _setup_map_match(data: GameData, path: String) -> String:
	map = MapData.load_file(path)
	if not map.is_valid():
		var err: String = map.errors[0] if not map.errors.is_empty() else "invalid map"
		map = null
		return err
	var enemy_sides: Array[String] = []
	for id: String in data.factions:
		enemy_sides.append(id)
	for id: String in data.species:
		enemy_sides.append(id)
	enemy_sides.sort()
	OpponentSetup.resolve_random(opts, enemy_sides, int(opts["seed"]))
	var factions := {LOCAL_PLAYER: str(opts["you"]), AI_PLAYER: str(opts["ai"])}
	for p: int in factions:
		# A species pick (red_ants) plays its faction with the species' buildings.
		if data.species.has(factions[p]):
			species[p] = factions[p]
			factions[p] = str(data.species[factions[p]])
		if not data.factions.has(factions[p]):
			map = null
			return "unknown faction '%s'" % factions[p]
	world = World.new(data, int(opts["seed"]), maxi(map.players, 2), bool(opts["arena"]) or bool(opts["tour"]))
	world.set_rules(_match["rules"])
	# populate() also installs the terrain grid (water/cliffs, diggable).
	# Wave modes hand the AI slot to the waves (no base, no AI).
	var res := MapSetup.populate(world, map, factions, MatchMode.faction_starts(data),
		{LOCAL_PLAYER: species[LOCAL_PLAYER], AI_PLAYER: species[AI_PLAYER]}, AI_PLAYER)
	for e: String in res["errors"]:
		push_warning("map: %s" % e)
	_link_map_tunnels(res["entity_ids"])
	var camp_level := {}
	for c in map.creep_camps:
		camp_level[c["id"]] = int(c.get("level", 1))
	for u in map.units:
		if u.has("camp") and res["entity_ids"].has(u["id"]):
			_creep_levels[int(res["entity_ids"][u["id"]])] = camp_level.get(u["camp"], 1)
	if bool(opts["sandbox"]) or world.rules.sandbox:
		Playtest.add_sandbox_buildings(world, map, factions)
	var size := map.world_size()
	world.map_bounds = Rect2i(0, 0, Fixed.from_float(size.x), Fixed.from_float(size.y))
	camera_rig.bounds = Rect2(Vector2.ZERO, size)
	# Terrain replaces the flat demo ground; heights flow through one hook.
	$Ground.visible = false
	terrain = TerrainRenderer.new()
	add_child(terrain)
	terrain.set_map(map)
	var m := map
	EntityViews.height_at = func(x: float, z: float) -> float: return m.height_at(Vector2(x, z))
	camera_rig.height_at = EntityViews.height_at
	camera_rig.terrain_ray = func(o: Vector3, d: Vector3) -> Variant: return terrain.raycast(o, d)
	for d in map.doodads:
		var v: Node3D = ObjectVisuals.make_doodad(str(d["doodad"]), float(d.get("scale", 1.0)))
		v.position = Vector3(d["x"], map.height_at(Vector2(d["x"], d["y"])), d["y"])
		v.rotation.y = -deg_to_rad(float(d.get("facing", 0.0)))
		add_child(v)
	if bool(opts["arena"]) and not pending_snapshot.is_empty():
		var snap := pending_snapshot
		pending_snapshot = {}
		var err := Sandbox.restore(world, snap)
		if not err.is_empty():
			push_warning("sandbox snapshot: %s" % err)
		_restore_message = "Snapshot loaded (%d:%02d)" % [world.tick / World.TICK_RATE / 60, world.tick / World.TICK_RATE % 60] \
			if err.is_empty() else "Snapshot did not match this arena: %s" % err
	# --difficulty overrides the mode's rules.ai_difficulty ("normal" = Medium).
	if not bool(opts["no-ai"]) and world.rules.ai_enabled:
		var difficulty := str(opts["difficulty"]) if not str(opts["difficulty"]).is_empty() else str(world.rules.ai_difficulty)
		ai = Playtest.make_bot(world, map, AI_PLAYER, LOCAL_PLAYER, difficulty, str(opts["personality"]),
			str(factions[AI_PLAYER]), species[AI_PLAYER], int(opts["seed"]))
		if BotLogFile.wanted(bool(opts["bot-log"])):
			BotLogFile.start(ai)
		if bool(opts["spectate"]):
			ai_self = Playtest.make_bot(world, map, LOCAL_PLAYER, AI_PLAYER, difficulty, str(opts["personality"]),
				str(factions[LOCAL_PLAYER]), species[LOCAL_PLAYER], int(opts["seed"]) + 1)
	return ""


## Map tunnel pairs: both ends share tunnel_id and name each other in
## linked_to (map object ids), which populate() maps to sim entity ids.
func _link_map_tunnels(entity_ids: Dictionary) -> void:
	for b in map.buildings:
		if not b.has("tunnel_id") or not b.has("linked_to"):
			continue
		var a := world.get_entity(int(entity_ids.get(b["id"], -1)))
		var c := world.get_entity(int(entity_ids.get(b["linked_to"], -1)))
		if a == null or c == null or a.id > c.id:
			continue
		if world.data.buildings[a.type_id].is_tunnel() and world.data.buildings[c.type_id].is_tunnel():
			world.link_tunnels(a, c)
		else:
			push_warning("map: tunnel %s links a building without a tunnel" % b["id"])


func _map_focus() -> Vector3:
	var p := Playtest.start_of(map, LOCAL_PLAYER)
	var parts := str(opts["focus"]).split(",")
	if parts.size() == 2:
		p = Vector2(parts[0].to_float(), parts[1].to_float())
	return Vector3(p.x, 0, p.y)


func _setup_demo_world(data: GameData) -> void:
	map = null
	EntityViews.height_at = Callable()
	world = World.new(data, int(opts["seed"]), 2)
	world.set_rules(_match["rules"])
	_setup_match()
	camera_rig.bounds = Rect2(-MAP_HALF, -MAP_HALF, MAP_HALF * 2, MAP_HALF * 2)
	var half := Fixed.from_float(MAP_HALF)
	world.map_bounds = Rect2i(-half, -half, half * 2, half * 2)


func _process(delta: float) -> void:
	# The match is decided (or the sandbox is paused): freeze the sim, keep rendering.
	if world.game_over or sim_paused:
		delta = 0.0
	if sim_paused:
		_accumulator = 0.0
	_accumulator += delta
	# Fixed-rate sim, decoupled from rendering: step whole ticks out of the
	# accumulator, but never spend more than the frame budget doing it.
	# The sandbox fast-forward shortens the real time per tick.
	var per_tick := tick_seconds / speed_mult
	var t0 := Time.get_ticks_usec()
	var steps := 0
	while _accumulator >= per_tick and steps < 5 * speed_mult:
		_step_sim()
		_accumulator -= per_tick
		steps += 1
		if Time.get_ticks_usec() - t0 > SIM_FRAME_BUDGET_USEC * speed_mult:
			break
	_accumulator = minf(_accumulator, per_tick * MAX_BACKLOG_TICKS)
	selection.prune()
	camera_rig.selection_dragging = _dragging
	if _dragging:
		# The camera can scroll under a held box; keep its start corner pinned.
		_update_drag_rect(get_viewport().get_mouse_position())
	views.sync(_accumulator / per_tick, selection.ids)
	sky_cycle.update(world, delta)
	target_rings.show_attack_targets(selection.ids)
	fog.update_ring(selection.primary_id(), views.interpolated_position(selection.primary_id()), delta)
	if fog_button != null:
		fog_button.refresh(fog.button_state())
	_idle_check -= delta
	if _idle_check <= 0.0:
		_idle_check = 0.25
		_update_idle_workers()
	_update_hover()
	# Routes shown: the selection's; with Shift also the hovered own unit
	# and every own building's rally route.
	var shown: Array[int] = selection.ids
	if hover.shift:
		shown = selection.ids.duplicate()
		if hover.kind == HoverInfo.Kind.FRIENDLY and _hovered != null and _hovered.is_unit() and not shown.has(_hovered.id):
			shown.append(_hovered.id)
		for e in world.entities():
			if e.kind == Entity.Kind.BUILDING and e.owner == LOCAL_PLAYER and not e.rally_queue.is_empty() and not shown.has(e.id):
				shown.append(e.id)
	order_lines.selected = shown
	_update_route_marks(shown)
	if not placing.is_empty():
		_update_ghost(_pointer)


## Changes how fast game time runs (not what happens: the sim tick is fixed),
## and remembers it in user://settings.cfg when `persist`.
func set_game_speed(speed: int, persist: bool = true) -> void:
	game_speed = clampi(speed, 0, GameSpeed.NAMES.size() - 1)
	tick_seconds = GameSpeed.tick_seconds(game_speed)
	if persist:
		Settings.save_speed(game_speed)


# --- Data and match setup ---

## Prefers the shared data/ folder; falls back to test fixtures when it is
## missing or invalid so the client always starts.
func _load_data() -> GameData:
	_match = MatchMode.resolve(opts)
	for e: String in _match["errors"]:
		push_warning("mods/mode: %s" % e)
	if _match["data"] != null:
		_data_source = "mods: " + " > ".join(_match["rules"].mods)
		return _match["data"]
	var dir := DataLoader.default_data_dir()
	var data := DataLoader.load_dir(dir)
	if data.is_valid() and not data.factions.is_empty():
		_data_source = dir.get_file()
		return data
	push_warning("data/ not usable (%d errors), using test fixtures. First: %s" % [data.errors.size(),
		data.errors[0] if not data.errors.is_empty() else "no factions"])
	_data_source = "test fixtures"
	return DataLoader.load_dir(ProjectSettings.globalize_path(FIXTURE_DIR))


## Each player gets their faction's start block, resource fields, and (until
## building construction exists in M2) one of each building that mutates
## their worker, so the mutation economy can be played now.
func _setup_match() -> void:
	var faction_ids := world.data.factions.keys()
	faction_ids.sort()
	var picks: Array[String] = ["ants" if world.data.factions.has("ants") else faction_ids[0]]
	# Spiders stay the default opponent now that more factions (bees) sort before them.
	var second: String = "spiders" if world.data.factions.has("spiders") and picks[0] != "spiders" \
		else (faction_ids[1] if faction_ids.size() > 1 and faction_ids[1] != picks[0] else faction_ids[0])
	picks.append(second)
	for p in 2:
		var base := BASES[p]
		world.spawn_faction_start(p, picks[p], _fp(base))
		var f: GameData.FactionDef = world.data.factions[picks[p]]
		var mutators: Array[String] = []
		for m: GameData.MutationDef in world.data.mutations.values():
			# Species-only buildings belong to a species pick, not the base faction.
			if m.from_unit == f.worker and not mutators.has(m.building) \
					and not world.data.species_only.has(m.building):
				mutators.append(m.building)
		mutators.sort()
		var side := 1.0 if p == 0 else -1.0
		for i in mutators.size():
			var offset := Vector2((i - (mutators.size() - 1) / 2.0) * 7.0, -8.0) * side
			world.spawn_building(mutators[i], p, _fp(base + offset))
		world.spawn_resource("food", RESOURCE_AMOUNT, _fp(base + Vector2(-12, 9) * side))
		world.spawn_resource("food", RESOURCE_AMOUNT, _fp(base + Vector2(-15, 2) * side))
		world.spawn_resource("minerals", RESOURCE_AMOUNT, _fp(base + Vector2(11, 10) * side))
		world.spawn_resource("minerals", RESOURCE_AMOUNT, _fp(base + Vector2(15, 3) * side))
	world.spawn_resource("minerals", RESOURCE_AMOUNT * 2, _fp(Vector2.ZERO))


static func _fp(v: Vector2) -> Vector2i:
	return Vector2i(Fixed.from_float(v.x), Fixed.from_float(v.y))


static func _fp3(v: Vector3) -> Vector2i:
	return Vector2i(Fixed.from_float(v.x), Fixed.from_float(v.z))


# --- Sim stepping ---

func _step_sim() -> void:
	views.snapshot()
	if ai != null and ai_enabled:
		ai.think()
		BotLogFile.flush(ai, world.tick)
	if ai_self != null:
		ai_self.think()
	if tour_player != null:
		tour_player.before_step()
	world.step()
	if tour_player != null:
		tour_player.after_step(world.events)
	# "Ready to evolve" markers for the selection, once a second (it scans buildings).
	if world.tick % World.TICK_RATE == 0:
		hud.health_bars.ready_ids = EvolutionLogic.ready_ids(world, LOCAL_PLAYER, selection.ids)
	combat_fx.on_events(world.events)
	vfx.on_events(world.events)
	for note in fog.on_events(world.events, func(at: Vector3) -> void: hud.minimap.ping(at, Color("ff4a3a"))):
		hud.show_message(note, 3.0)
	for note in ability_input.on_events(world.events):
		hud.show_message(note, 4.0)
	for ev in world.events:
		match ev["type"]:
			"deposited":
				if ev["player"] == LOCAL_PLAYER:
					hud.income.record(world.tick, ev["resource"], ev["amount"])
			"depleted":
				_on_node_depleted(ev["id"])
			"died":
				if ev["owner"] == LOCAL_PLAYER:
					stats["lost"] += 1
				elif ev["owner"] >= 0:
					stats["killed" if ev["kind"] == Entity.Kind.UNIT else "razed"] += 1
			"game_over":
				_cancel_targeting()
				var result: String = world.victory.result_for(LOCAL_PLAYER)
				var s := stats.duplicate()
				s["time"] = world.tick / World.TICK_RATE
				hud.message_label.visible = false
				hud.end_screen.show_result(result, s)
				_update_mouse_mode()
			"raid_warning":
				if ev["player"] == LOCAL_PLAYER:
					hud.show_message(String(ev["text"]), 6.0)
					hud.minimap.raid_ping(EntityViews.to_3d(ev["target_pos"]), EntityViews.to_3d(ev["from"]),
						float(ev["eta_ticks"]) / World.TICK_RATE, bool(ev.get("boss", false)) or ev["kind"] in ["hazard", "sky"])
			"raid_defeated":
				if ev["player"] == LOCAL_PLAYER:
					hud.show_message("Raid repelled", 3.0)
			"rejected":
				if ev.get("player", LOCAL_PLAYER) == LOCAL_PLAYER:
					hud.show_error(String(ev["reason"]).capitalize())
			"construction_paused":
				var site := world.get_entity(ev["id"])
				if site != null and site.owner == LOCAL_PLAYER:
					hud.show_error("%s is waiting for builders (%d of %d): right-click it with more workers" % [
						world.data.buildings[site.type_id].name, ev["active"], ev["required"]])
			"construction_finished":
				if ev["player"] == LOCAL_PLAYER:
					hud.show_message("%s complete" % world.data.buildings[ev["building"]].name)
			"trained":
				if ev["player"] == LOCAL_PLAYER:
					hud.show_message("%s ready" % world.data.units[ev["unit"]].name, 2.0)
			"fusion_waiting", "fusion_timeout":
				if ev["player"] == LOCAL_PLAYER:
					hud.show_message(ev["text"] if ev["type"] == "fusion_waiting" else "Fusion timed out: the unit came back out", 3.0)
			"mutation_started":
				if selection.has(ev["id"]):
					_reselect_on_exit[ev["id"]] = true
			"mutated":
				# Same id for an infusion; a new id for a new unit type: groups
				# and the selection follow the unit either way.
				selection.replace_id(ev["from_id"], ev["to_id"])
				if _reselect_on_exit.has(ev["from_id"]):
					_reselect_on_exit.erase(ev["from_id"])
					if selection.ids.is_empty():
						selection.click(world.get_entity(ev["to_id"]), false)
				hud.set_groups(selection.groups)
				var out := world.get_entity(ev["to_id"])
				if out != null and out.owner == LOCAL_PLAYER:
					hud.show_message("%s ready" % world.evolution.display_name(out))
				if evolution_view.is_open():
					evolution_view.refresh()
			"hero_level_up", "hero_revived":
				hud.hero_panel.flash_hero(ev["id"])


## Entity under the cursor for resource tooltips (re-picked when it moves).
func _update_hover() -> void:
	var p := _pointer
	if p != _last_hover_pos or Engine.get_process_frames() % 10 == 0:
		_last_hover_pos = p
		_hovered = null if hud.is_over_hud(p) else _entity_at(p)
	if _hovered != null and not _hovered.alive:
		_hovered = null
	var e := _hovered
	hud.health_bars.hovered = e.id if e != null else -1
	hud.health_bars.hover_pos = p
	var units := selection.is_commandable()
	var workers := false
	var can_attack := false
	if units:
		for id in selection.active_ids():
			var u := world.get_entity(id)
			if u == null or not u.is_unit() or u.owner != LOCAL_PLAYER:
				continue
			workers = workers or world.data.units[u.type_id].gather_amount > 0
			can_attack = can_attack or (e != null and world.can_attack(u, e))
	hover.update(e, Input.is_key_pressed(KEY_SHIFT), units, workers, can_attack, targeting,
		ability_input.is_active(), not placing.is_empty(), get_process_delta_time())
	hud.health_bars.hover_color = hover.color
	hud.health_bars.hover_details = hover.details


# --- World input ---

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if hud.is_over_hud(mb.position):
			return
		if tour_player != null:
			get_viewport().set_input_as_handled()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT and sandbox_panel != null \
				and sandbox_panel.on_world_click(camera_rig.screen_to_ground(mb.position), mb.shift_pressed):
			get_viewport().set_input_as_handled()
			return
		if mb.button_index == MOUSE_BUTTON_RIGHT and sandbox_panel != null and sandbox_panel.armed:
			sandbox_panel.armed = false
			get_viewport().set_input_as_handled()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.ctrl_pressed and _remove_route_mark(mb.position):
			get_viewport().set_input_as_handled()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if not placing.is_empty():
				if Engine.get_process_frames() != _mode_frame:
					_place_building(mb.position, mb.shift_pressed)
			elif ability_input.is_active():
				_resolve_ability(_entity_at(mb.position), camera_rig.screen_to_ground(mb.position), mb.shift_pressed)
			elif not targeting.is_empty():
				_resolve_target(_entity_at(mb.position), camera_rig.screen_to_ground(mb.position), mb.shift_pressed)
			elif mb.double_click:
				selection.select_same_type(_entity_at(mb.position), _on_screen_entities(), mb.shift_pressed)
			else:
				_drag_start = mb.position
				_drag_start_ground = camera_rig.screen_to_ground(mb.position)
				_dragging = true
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			if not targeting.is_empty() or not placing.is_empty() or ability_input.is_active():
				_cancel_targeting()
			else:
				_right_click(mb.position, mb.shift_pressed)
			get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		if _handle_key(event as InputEventKey):
			get_viewport().set_input_as_handled()


## Drag tracking lives in _input so a release over the HUD still ends the box.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_pointer = event.position
	if not _dragging:
		return
	if event is InputEventMouseMotion:
		_update_drag_rect(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_dragging = false
		_drag_start = _drag_start_screen()
		hud.set_drag_rect(Rect2(), false)
		_finish_left_click(event.position, event.shift_pressed, event.ctrl_pressed)


## Where the box's start corner is on screen now (it moves if the camera did).
func _drag_start_screen() -> Vector2:
	var cam: Camera3D = camera_rig.camera
	if _drag_start_ground == null or cam.is_position_behind(_drag_start_ground):
		return _drag_start
	return cam.unproject_position(_drag_start_ground)


func _update_drag_rect(pointer: Vector2) -> void:
	var start := _drag_start_screen()
	var rect := Rect2(start, pointer - start).abs()
	hud.set_drag_rect(rect, rect.size.length() > DRAG_THRESHOLD)


func _finish_left_click(release_pos: Vector2, shift: bool, ctrl: bool) -> void:
	var rect := Rect2(_drag_start, release_pos - _drag_start).abs()
	if rect.size.length() > DRAG_THRESHOLD:
		selection.box(_entities_in_rect(rect), shift)
		return
	var hit := _entity_at(release_pos)
	if ctrl and hit != null:
		selection.select_same_type(hit, _on_screen_entities(), shift)
	else:
		selection.click(hit, shift)


func _handle_key(k: InputEventKey) -> bool:
	var code := k.physical_keycode
	if tour_player != null:
		# The tour is non-interactive: Esc skips back to the menu.
		if code == KEY_ESCAPE:
			_back_to_menu()
		return true
	if sandbox_panel != null and k.ctrl_pressed and k.shift_pressed:
		if code == KEY_D:
			sandbox_panel.toggle()
			return true
		if code == KEY_S:
			sandbox_spawn_at_pointer()
			return true
	if code >= KEY_1 and code <= KEY_9:
		_group_key(code - KEY_0, k.ctrl_pressed, k.shift_pressed)
		return true
	if evolution_view != null and evolution_view.is_open() and (code == KEY_ESCAPE or code == KEY_T):
		evolution_view.close_panel()
		return true
	if code == KEY_ESCAPE and (not targeting.is_empty() or not placing.is_empty() or ability_input.is_active()):
		_cancel_targeting()
		return true
	if code >= KEY_F1 and code <= KEY_F3:
		# WC3: F1/F2/F3 select hero 1/2/3; a quick second press centres on it.
		var n := code - KEY_F1
		var tag := -1 - n
		_select_hero(hud.hero_panel.hero_id(n), _last_group_key == tag and \
			Time.get_ticks_msec() / 1000.0 - _last_group_time < GROUP_DOUBLE_TAP)
		_last_group_key = tag
		_last_group_time = Time.get_ticks_msec() / 1000.0
		return true
	if code == FogSettings.TOGGLE_KEY:
		toggle_fog()
		return true
	# On a card sub-page (Build, Mutate) its letters win over spell keys: E is
	# the Evolution Spire there even for a worker whose heal is on E.
	if hud.command_card.page() != "main" and not k.ctrl_pressed and hud.command_card.handle_hotkey(k.keycode):
		return true
	if selection.is_commandable() and hud.ability_bar.handle_hotkey(k.keycode, k.ctrl_pressed):
		return true
	if code == KEY_TAB:
		selection.cycle_subgroup(k.shift_pressed)
		return true
	if code == KEY_Y and k.ctrl_pressed:
		_clear_rally()
		return true
	if code == KEY_F8:
		# A second press soon after (or Shift) takes all idle workers.
		var now := Time.get_ticks_msec() / 1000.0
		if k.shift_pressed or now - _idle_key_time < GROUP_DOUBLE_TAP:
			select_all_idle_workers()
		else:
			select_next_idle_worker()
		_idle_key_time = now
		return true
	# Help is F12: F9 is the collision debug overlay, F10 the FPS overlay.
	if code == KEY_F12:
		hud.help_panel.toggle()
		return true
	# F10 belongs to the graphics FPS overlay.
	if code == KEY_ESCAPE and k.shift_pressed:
		_back_to_menu()
		return true
	if selection.is_commandable():
		if hud.command_card.handle_hotkey(k.keycode):
			return true
	# Buildings selected: their card (train buttons) answers hotkeys too.
	elif not selection.ids.is_empty() and hud.command_card.handle_hotkey(k.keycode):
		return true
	# T when the card does not use it: the Evolution Tree (T, T from units).
	if code == KEY_T:
		_toggle_evolution_tree()
		return true
	return false


func _group_key(n: int, ctrl: bool, shift: bool) -> void:
	if ctrl:
		selection.assign_group(n)
		hud.show_message("Group %d set" % n, 1.5)
	elif shift:
		selection.add_to_group(n)
	else:
		var now := Time.get_ticks_msec() / 1000.0
		var double_tap := n == _last_group_key and now - _last_group_time < GROUP_DOUBLE_TAP
		_last_group_key = n
		_last_group_time = now
		if selection.recall_group(n) and double_tap:
			_focus_on_selection()
	hud.set_groups(selection.groups)


func _focus_on_selection() -> void:
	var sum := Vector3.ZERO
	for id in selection.ids:
		sum += EntityViews.to_3d(world.get_entity(id).position)
	if not selection.ids.is_empty():
		camera_rig.focus(sum / selection.ids.size())


# --- Orders ---

func _right_click(screen_pos: Vector2, shift: bool) -> void:
	var target := _entity_at(screen_pos)
	var ground: Variant = camera_rig.screen_to_ground(screen_pos)
	if target != null and ground != null:
		# Mark the target itself, not the ground behind its silhouette.
		ground = _ground_under(target)
	_smart_command(target, ground, shift)


func _smart_command(target: Entity, ground: Variant, shift := false) -> void:
	if ground == null:
		return
	if not selection.is_commandable():
		_set_rally(ground, target, shift)
		return
	_issue(Orders.smart(world, LOCAL_PLAYER, selection.ids, target, _fp3(ground), shift), ground, target)


## Mutation button on a building's card: the nearest suitable worker of the
## player (idle first, then gatherers) walks in.
func _mutate_from_building(mutation_id: String) -> void:
	var m: GameData.MutationDef = world.data.mutations[mutation_id]
	var building: Entity = null
	for id in selection.active_ids():
		var e := world.get_entity(id)
		if e != null and e.kind == Entity.Kind.BUILDING and e.type_id == m.building and not e.constructing:
			building = e
			break
	if building == null:
		return
	var best: Entity = null
	var best_score := INF
	for e in world.entities():
		if e.owner != LOCAL_PLAYER or not e.is_unit() or e.type_id != m.from_unit or e.mutating or e.hidden:
			continue
		if e.order != Entity.Order.IDLE and e.order != Entity.Order.GATHER:
			continue
		# Idle workers go before gatherers; then the closest.
		var score := Fixed.to_float(Fixed.dist(e.position, building.position)) + (0.0 if e.order == Entity.Order.IDLE else 1000.0)
		if score < best_score:
			best = e
			best_score = score
	if best == null:
		hud.show_error("No %s available to mutate" % world.data.units[m.from_unit].name)
		return
	var why: String = hud.command_card.shortfall_text(m.cost)
	if not why.is_empty():
		hud.show_error(why)
		return
	_issue(Orders.mutate_at(world, LOCAL_PLAYER, [best.id] as Array[int], mutation_id, building), _ground_under(building), building)
	hud.show_message("%s walks into the %s" % [world.data.units[m.from_unit].name, world.data.buildings[m.building].name], 2.0)


## Evolution Tree screen and the HUD button for it; every player's species
## goes to the sim (evolution reads it for set bonuses and the super form).
func _setup_evolution() -> void:
	for p in mini(species.size(), world.species.size()):
		world.set_species(p, species[p])
	evolution_view = EvolutionTreeView.new()
	evolution_view.name = "EvolutionTree"
	evolution_view.world = world
	evolution_view.local_player = LOCAL_PLAYER
	evolution_view.species = species[LOCAL_PLAYER]
	hud.help_panel.add_sibling(evolution_view)
	var help_button: Node = hud.find_child("HelpButton", true, false)
	if help_button != null:
		var b := Button.new()
		b.name = "EvolutionTreeButton"
		b.text = "Tree"
		b.tooltip_text = "Evolution Tree (T)"
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_toggle_evolution_tree)
		help_button.add_sibling(b)


func _toggle_evolution_tree() -> void:
	evolution_view.selection = selection.active_ids()
	evolution_view.toggle()


## Card and targeting label for an evolution step.
func _step_name(m: GameData.MutationDef) -> String:
	for id in selection.active_ids():
		var u := world.get_entity(id)
		if u != null and u.is_unit() and world.mutation_rules.resolve(u, _any_building(m.building), m.id) != null:
			return EvolutionLogic.step_title(world, u, m)
	return "Evolve"


func _any_building(type_id: String) -> Entity:
	for e in world.entities():
		if e.kind == Entity.Kind.BUILDING and e.owner == LOCAL_PLAYER and e.type_id == type_id and not e.constructing:
			return e
	return null


## Rally for the selected own buildings (right-click, or Rally then
## click): Shift appends a waypoint to the route, otherwise it replaces it.
## `kind` "" picks from the target: resource -> gather, own unit -> follow,
## else move; "attack" makes an attack-move point.
func _set_rally(at: Vector3, target: Entity = null, shift := false, kind := "") -> void:
	var cmds := Orders.rally(world, LOCAL_PLAYER, selection.ids, target, _fp3(at), shift, kind)
	if cmds.is_empty():
		return
	for c in cmds:
		world.issue(c)
	var k: String = cmds[0].rally[0]["kind"]
	var col: Color = OrderPaths.COLORS.get(k, Color("ffcf5a"))
	if target != null and k != "move" and k != "attack":
		target_rings.on_target(target, col)
	else:
		target_rings.on_ground(at, col)
	hud.show_message("Rally %s%s" % ["waypoint added" if shift else "point set",
		": new workers gather there" if k == "gather" else ""], 1.5)


## Numbered waypoint markers for every shown route (units and buildings,
## same code: route_edit.gd); drawn by the HUD overlay.
func _update_route_marks(ids: Array[int]) -> void:
	var marks: Array[Dictionary] = []
	for id in ids:
		var e := world.get_entity(id)
		if e == null or e.owner != LOCAL_PLAYER:
			continue
		for p in RouteEdit.numbered(world, e):
			marks.append({"at": EntityViews.to_3d(p["pos"]), "n": p["n"], "id": id,
				"color": OrderPaths.COLORS.get(p["kind"], Color.WHITE)})
	hud.health_bars.route_marks = marks


## Ctrl+click on a waypoint marker removes that waypoint. True if one was hit.
func _remove_route_mark(screen_pos: Vector2) -> bool:
	var cam: Camera3D = camera_rig.camera
	for m: Dictionary in hud.health_bars.route_marks:
		var at: Vector3 = m["at"]
		if cam.is_position_behind(at) or cam.unproject_position(at).distance_to(screen_pos) > 14.0:
			continue
		var e := world.get_entity(m["id"])
		var cmds := RouteEdit.without(world, LOCAL_PLAYER, e, m["n"])
		if cmds.is_empty():
			hud.show_error("That step cannot be removed")
		else:
			for c in cmds:
				world.issue(c)
			hud.show_message("Waypoint %d removed" % m["n"], 1.5)
		return true
	return false


## Ctrl+Y / Clear rally: drops the selected buildings' routes.
func _clear_rally() -> void:
	var ids := Orders.own_buildings(world, LOCAL_PLAYER, selection.ids)
	if ids.is_empty():
		return
	world.issue(Command.clear_rally(world.tick, LOCAL_PLAYER, ids))
	hud.show_message("Rally cleared", 1.5)


func _ground_under(e: Entity) -> Vector3:
	var p: Variant = views.interpolated_position(e.id)
	return p if p != null else EntityViews.to_3d(e.position)


func _on_card_action(action: String, arg: String) -> void:
	match action:
		"stop":
			_issue(Orders.stop(world, LOCAL_PLAYER, selection.ids))
		"hold":
			_issue(Orders.hold(world, LOCAL_PLAYER, selection.ids))
		"building_mutate":
			_mutate_from_building(arg)
		"evolution_tree":
			_toggle_evolution_tree()
		"mutate":
			# WC3 style: pick the evolution, then click the building to enter
			# (the buildings that offer it glow). "id@element" picks at a fork.
			_cancel_targeting()
			var parts := arg.split("@")
			var m: GameData.MutationDef = world.data.any_mutation(parts[0])
			_mutate_aspect = parts[1] if parts.size() > 1 else ""
			var what := _step_name(m)
			input_mode.enter(InputMode.Mode.MUTATE_PICK, parts[0], what)
			hud.set_targeting("%s: left-click your %s   (right-click or Esc cancels)" % [
				what, world.data.buildings[m.building].name])
		"rally", "rally_attack":
			_cancel_targeting()
			input_mode.enter(InputMode.Mode.RALLY_SET, "attack" if action == "rally_attack" else "")
			hud.set_targeting("Rally%s: left-click where new units should go   (Shift adds waypoints, Esc cancels)" % [
				" (attack-move)" if action == "rally_attack" else ""])
		"clear_rally":
			_clear_rally()
		"train":
			_issue(Orders.train(world, LOCAL_PLAYER, selection.active_ids(), arg))
		"burrow", "unburrow":
			_issue(Orders.burrow(world, LOCAL_PLAYER, selection.ids, action == "burrow"))
		"build":
			_cancel_targeting()
			var def: GameData.BuildingDef = world.data.buildings[arg]
			# Cost first, with a clear reason, before any ghost appears.
			var short: String = hud.command_card.shortfall_text(def.cost)
			if not short.is_empty():
				hud.show_error("%s: %s" % [def.name, short])
				return
			enter_build_place(arg)
		"move", "gather", "attack", "patrol":
			_cancel_targeting()
			input_mode.enter({"move": InputMode.Mode.MOVE, "gather": InputMode.Mode.GATHER_PICK,
				"attack": InputMode.Mode.ATTACK_MOVE, "patrol": InputMode.Mode.PATROL}[action])
			var what: String = {"gather": "resource node", "attack": "enemy or point"}.get(action, "point")
			hud.set_targeting("%s: left-click a %s   (Shift queues, right-click or Esc cancels)" % [
				"Attack" if action == "attack" else action.capitalize(), what])


func _resolve_target(target: Entity, ground: Variant, shift := false) -> void:
	if ground == null:
		return
	match targeting:
		"move":
			_issue(Orders.move(world, LOCAL_PLAYER, selection.ids, _fp3(ground), shift), ground)
		"attack":
			var hit := Orders.attack(world, LOCAL_PLAYER, selection.ids, target, shift)
			if not hit.is_empty():
				_issue(hit, _ground_under(target), target)
			else:
				_issue(Orders.attack_move(world, LOCAL_PLAYER, selection.ids, _fp3(ground), shift), ground)
		"patrol":
			_issue(Orders.patrol(world, LOCAL_PLAYER, selection.ids, _fp3(ground), shift), ground)
		"rally":
			_set_rally(_ground_under(target) if target != null else ground, target, shift, input_mode.arg)
		"gather":
			var cmds := Orders.gather(world, LOCAL_PLAYER, selection.ids, target, shift)
			if cmds.is_empty():
				# WC3 keeps the cursor armed after an invalid target.
				hud.show_error("Must target a resource node")
				return
			_issue(cmds, _ground_under(target), target)
		"mutate":
			var m: GameData.MutationDef = world.data.any_mutation(targeting_arg)
			var cmds := Orders.mutate_at(world, LOCAL_PLAYER, selection.active_ids(), targeting_arg, target, shift,
				_mutate_aspect)
			if cmds.is_empty():
				hud.show_error("Must target your finished %s" % world.data.buildings[m.building].name)
				return
			var why: String = hud.command_card.shortfall_text(
				world.mutation_rules.cost_for(world.get_entity(cmds[0].unit_ids[0]), m))
			if not why.is_empty():
				# The sim would refuse at the door; say so now, in red.
				hud.show_error(why)
				return
			_issue(cmds, _ground_under(target), target)
	# SC2: holding shift keeps the targeting cursor for the next waypoint.
	if not shift:
		_cancel_targeting()


func _place_building(screen_pos: Vector2, shift: bool) -> void:
	var ground: Variant = camera_rig.screen_to_ground(screen_pos)
	if ground == null:
		return
	var reason := Placement.check(world, LOCAL_PLAYER, placing, ground)
	if not reason.is_empty():
		hud.show_error("Can't build there: %s" % reason)
		return
	var site: Vector3 = Placement.snap(ground)
	var cmds := Orders.build(world, LOCAL_PLAYER, selection.active_ids(), placing, Placement.to_fixed(site), shift)
	if cmds.is_empty():
		hud.show_error("No selected worker can build that")
		return
	_issue(cmds, site)
	var def: GameData.BuildingDef = world.data.buildings[placing]
	var sent := Orders.crew_of(cmds)
	if sent < def.workers_required:
		hud.show_error("%s needs %d workers (%d assigned): right-click the site with %d more" % [def.name,
			def.workers_required, sent, def.workers_required - sent])
	if not shift:
		_cancel_targeting()


## Building placement, from the card button (click) or its hotkey: one
## entry so both behave the same. The ghost shows at once at the ground
## under the cursor; while the cursor is still on the card it is faded,
## over the world it is green / red. The click that pressed the button is
## not also a world click (it was the GUI's, and a same-frame world press
## is ignored).
func enter_build_place(building_id: String) -> void:
	var def: GameData.BuildingDef = world.data.buildings[building_id]
	input_mode.enter_build_place(building_id, def.name)
	_mode_frame = Engine.get_process_frames()
	ghost.show_for(building_id, Fixed.to_float(def.radius))
	_sync_pointer()
	_update_ghost(_pointer)
	hud.set_targeting("Place %s: left-click   (Shift keeps placing, right-click or Esc cancels)" % def.name)


## The real cursor (windowed); headless keeps the last pushed motion.
func _sync_pointer() -> void:
	if DisplayServer.get_name() != "headless":
		_pointer = get_viewport().get_mouse_position()


func _update_ghost(screen_pos: Vector2) -> void:
	var ground: Variant = camera_rig.screen_to_ground(screen_pos)
	if ground == null:
		ghost.visible = false
		return
	ghost.visible = true
	var site := Placement.snap(ground)
	site.y = EntityViews.ground_y(site.x, site.z)
	ghost.update(site, Placement.check(world, LOCAL_PLAYER, placing, ground).is_empty(), hud.is_over_hud(screen_pos))


## The armed mode is always visible: its card button lights up, a label
## follows the cursor, mutation targets glow.
func _on_mode_changed(_mode: int, _arg: String) -> void:
	hud.command_card.active_action = input_mode.button_action()
	hud.command_card.refresh()
	hud.health_bars.mode_label = input_mode.label()
	views.highlight_ids = _mutation_targets() if input_mode.mode == InputMode.Mode.MUTATE_PICK else ([] as Array[int])
	views.highlight_color = HoverInfo.FRIEND_COLOR


## Own finished buildings that offer the armed mutation.
func _mutation_targets() -> Array[int]:
	var out: Array[int] = []
	out.assign(EvolutionLogic.pick_targets(world, LOCAL_PLAYER, selection.active_ids(), input_mode.arg))
	return out


func _cancel_targeting() -> void:
	input_mode.cancel()
	_mutate_aspect = ""
	if ability_input != null:
		ability_input.cancel()
	if ghost != null:
		ghost.hide_ghost()
	hud.set_targeting("")


## Sends the commands and shows where they went (target_rings.gd): on a
## target a ring shrinks onto it (enemy red, friendly green, resource
## yellow), on the ground one expands (move green, attack-move red).
func _issue(cmds: Array[Command], ground: Variant = null, target: Entity = null) -> void:
	for c in cmds:
		world.issue(c)
	if cmds.is_empty():
		return
	var hostile := cmds.any(func(c: Command) -> bool:
		return c.type == Command.Type.ATTACK or c.type == Command.Type.ATTACK_MOVE)
	if target != null:
		var col := TargetRings.ENEMY if hostile else (TargetRings.RESOURCE if target.kind == Entity.Kind.RESOURCE
			else TargetRings.FRIEND)
		target_rings.on_target(target, col)
	elif ground != null:
		target_rings.on_ground(ground, ATTACK_COLOR if hostile else MOVE_COLOR)


# --- Abilities and heroes ---

func _setup_abilities() -> void:
	ability_input = AbilityInput.new()
	ability_input.name = "AbilityInput"
	ability_input.world = world
	ability_input.views = views
	ability_input.local_player = LOCAL_PLAYER
	ability_input.smart_cast = bool(opts["smartcast"])
	ability_input.pick_entity = _entity_at
	ability_input.pick_ground = func(p: Vector2) -> Variant: return camera_rig.screen_to_ground(p)
	add_child(ability_input)


## Bar slot or hotkey: no-target abilities and toggles go out at once, the
## rest arm targeting (or cast at the cursor with --smartcast).
func _on_ability_pressed(ability_id: String) -> void:
	_cancel_targeting()
	var res := ability_input.begin(ability_id, selection.active_ids(), get_viewport().get_mouse_position())
	_issue(res["commands"])
	if not str(res["hint"]).is_empty():
		# Needs a target: healing spells pick a friend, others anything.
		var a: GameData.AbilityDef = world.data.abilities[ability_id]
		var heals := a.effects.any(func(f) -> bool: return f.type == "heal")
		input_mode.enter(InputMode.Mode.HEAL_TARGET if heals else InputMode.Mode.ABILITY_TARGET, ability_id, a.name)
		hud.set_targeting(res["hint"])


func _resolve_ability(target: Entity, ground: Variant, shift: bool) -> void:
	var cmds := ability_input.resolve(target, ground, shift)
	if cmds.is_empty():
		hud.show_message("Invalid target")
		return
	for c in cmds:
		world.issue(c)
	# The area preview collapses onto the target, in the spell's colour.
	var a: GameData.AbilityDef = world.data.abilities.get(input_mode.arg)
	if a != null:
		var col: Color = hud.ability_bar._color_for(a)
		var area := Fixed.to_float(a.radius)
		if target != null:
			target_rings.on_target(target, col, area)
		elif ground != null:
			target_rings.on_point(ground, maxf(area, 1.5), 0.4, col)
	if not ability_input.is_active():
		_cancel_targeting()


func _select_hero(id: int, focus: bool) -> void:
	var e := world.get_entity(id)
	if e == null:
		return
	selection.click(e, false)
	# Clicking an avatar selects and centres on the hero (user rule); F-keys
	# centre on a second press.
	if focus:
		_focus_on_selection()


## Button count, and a throttled "Worker idle" notice with a minimap ping
## when a worker has just finished a task.
func _update_idle_workers() -> void:
	var idle := IdleWorkers.list(world, LOCAL_PLAYER)
	var worker_type := "ant_worker"
	if not idle.is_empty():
		worker_type = world.get_entity(idle[0]).type_id
	hud.idle_button.set_count(idle.size(), worker_type)
	var fresh := IdleWorkers.newly_idle(idle, _idle_busy)
	var now := Time.get_ticks_msec() / 1000.0
	if not fresh.is_empty() and now - _idle_notice_at >= IDLE_NOTICE_GAP and not world.game_over:
		_idle_notice_at = now
		hud.show_message("Worker idle", 2.5)
		hud.minimap.ping(_ground_under(world.get_entity(fresh[0])), Color("ffd34a"))
	_idle_busy.clear()
	for e in world.entities():
		if e.owner == LOCAL_PLAYER and e.is_unit() and not IdleWorkers.is_idle(world, e, LOCAL_PLAYER):
			_idle_busy[e.id] = true


## Selects the next idle worker (wrapping) and centres the camera on it.
func select_next_idle_worker() -> void:
	var idle := IdleWorkers.list(world, LOCAL_PLAYER)
	var id := IdleWorkers.next_after(idle, _idle_last)
	if id < 0:
		return
	_idle_last = id
	selection.click(world.get_entity(id), false)
	camera_rig.focus(_ground_under(world.get_entity(id)))


func select_all_idle_workers() -> void:
	var idle := IdleWorkers.list(world, LOCAL_PLAYER)
	if idle.is_empty():
		return
	var ents: Array[Entity] = []
	for id in idle:
		ents.append(world.get_entity(id))
	selection.box(ents, false)
	_focus_on_selection()


## A node ran out: tell the player if it was theirs to mine (their workers
## were on it, or it lay near one of their drop-offs) and ping the minimap.
func _on_node_depleted(id: int) -> void:
	var node := world.get_entity(id)
	var at: Variant = views.interpolated_position(id)
	if at == null and node != null:
		at = EntityViews.to_3d(node.position)
	if at == null:
		return
	var kind: String = node.resource_kind if node != null else _node_kinds.get(id, "minerals")
	var mine := false
	for e in world.entities():
		if e.owner != LOCAL_PLAYER:
			continue
		if e.is_unit() and e.order == Entity.Order.GATHER and e.target_id == id:
			mine = true
		elif e.kind == Entity.Kind.BUILDING and world.data.buildings[e.type_id].is_dropoff() \
				and EntityViews.to_3d(e.position).distance_to(at) < 25.0:
			mine = true
		if mine:
			break
	if not mine:
		return
	hud.show_message(ResourceInfo.depleted_message(kind), 4.0)
	hud.minimap.ping(at, Color("5cb8ff") if kind == "minerals" else Color("74d64e"))


# --- Fog of war ---

## Applies the match fog settings to the sim (match setup, before tick 0)
## and builds the client side. Mode: --fog, else the saved start-screen
## choice. Reveal is allowed vs bot and in the sandbox (every match the
## client starts today), not with --no-reveal (official versus).
func _setup_fog() -> void:
	var fs := FogSettings.load_fog()
	# Stage 1: the match rules decide fog (Classic = off); a stale saved [fog] mode must not
	# turn it back on. --fog still overrides for testing.
	var mode: String = str(opts["fog"]) if FogSettings.MODES.has(str(opts["fog"])) else str(world.rules.fog)
	var allow := not bool(opts["no-reveal"])
	if map == null:
		# The demo base spans -MAP_HALF..MAP_HALF: one vision cell per 2 units.
		var cells := int(MAP_HALF)
		world.vision.set_grid(cells, cells, 2 * Fixed.SCALE, PackedInt32Array(),
			Vector2i(Fixed.from_float(-MAP_HALF), Fixed.from_float(-MAP_HALF)))
	world.configure_fog({"mode": mode, "allow_reveal": allow, "reveal_map": allow and fs.reveal})
	fog = FogView.new()
	fog.name = "FogOfWar"
	fog.issue = func(c: Command) -> void: world.issue(c)
	add_child(fog)
	fog.setup(world, LOCAL_PLAYER, allow, fs)
	views.shows = fog.shows


## Fog check for effects at a ground point (spell areas, eggs, splashes).
func _vfx_point_shown(p: Vector2i) -> bool:
	if fog == null or not world.fog_enabled or fog.revealed():
		return true
	return world.vision.visibility(LOCAL_PLAYER, fog.cell_of(p)) == Vision.VISIBLE


## The eye button sits in the minimap frame's button column when the HUD has
## one (%MinimapButtons), else over the minimap's top-right corner.
func _setup_fog_button() -> void:
	hud.minimap.fog = fog
	fog_button = FogButton.new()
	fog_button.toggled_fog.connect(toggle_fog)
	var column := hud.get_node_or_null("%MinimapButtons")
	if column != null:
		column.add_child(fog_button)
	else:
		hud.minimap.add_child(fog_button)
		fog_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 4)
	fog_button.refresh(fog.button_state())


## F7 or the eye button: fog on/off in vs bot and sandbox (instant on screen,
## the sim follows next tick via Command.set_fog), else the vision ring.
func toggle_fog() -> void:
	hud.show_message(fog.toggle(), 2.0)
	fog_button.refresh(fog.button_state())


# --- Demo / Sandbox ---

func _setup_sandbox_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "SandboxLayer"
	layer.layer = 4
	add_child(layer)
	if bool(opts["tour"]):
		tour_player = DemoTourPlayer.new()
		tour_player.name = "DemoTour"
		add_child(tour_player)
		tour_player.setup(self, DemoTourPlayer.read_script())
		hud.show_message("Demo tour: sit back (Esc skips)", 4.0)
		return
	sandbox_panel = SandboxPanel.new()
	sandbox_panel.game = self
	layer.add_child(sandbox_panel)
	sandbox_panel.load_entries(world.data)
	sandbox_panel.sync_from_game()
	var open := Button.new()
	open.name = "SandboxButton"
	open.text = "Sandbox"
	open.tooltip_text = "Sandbox tools (Ctrl+Shift+D)"
	open.focus_mode = Control.FOCUS_NONE
	open.position = Vector2(12, 12)
	open.pressed.connect(sandbox_panel.toggle)
	layer.add_child(open)
	hud.show_message(_restore_message if not _restore_message.is_empty() else
		"Demo / Sandbox: Ctrl+Shift+D (or the Sandbox button) opens the tools", 6.0)


## Spawns the panel's picked entry under the mouse pointer.
func sandbox_spawn_at_pointer() -> void:
	var g: Variant = camera_rig.screen_to_ground(_pointer)
	if g != null and sandbox_panel != null:
		sandbox_panel.spawn_at(Vector2(g.x, g.z))


## What a snapshot needs to rebuild the same start.
func arena_setup() -> Dictionary:
	return {"args": Array(_args), "seed": int(opts["seed"])}


## Restarts the arena with the same flags; `snap` is replayed into it
## ({} = a fresh arena).
func restart_arena(snap: Dictionary) -> void:
	pending_snapshot = snap
	if snap.has("setup") and snap["setup"].has("args"):
		launch_args = PackedStringArray(snap["setup"]["args"])
	else:
		launch_args = _args
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _back_to_menu() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hover.reset_cursor()
	if ResourceLoader.exists(MENU_SCENE):
		get_tree().change_scene_to_file(MENU_SCENE)


## The pointer stays inside the window while a match is being played (edge
## scrolling then works the same windowed or fullscreen, and a second
## monitor cannot steal the cursor). Released when the window loses focus
## (alt-tab), on the end screen, in the menu, or if the setting is off.
func _update_mouse_mode() -> void:
	if not is_inside_tree():
		return
	Input.mouse_mode = mouse_mode_for(_settings != null and _settings.confine_mouse,
		DisplayServer.window_is_focused(), hud.end_screen.visible, get_tree().paused)


static func mouse_mode_for(confine: bool, focused: bool, end_screen: bool, paused: bool) -> Input.MouseMode:
	if confine and focused and not end_screen and not paused:
		return Input.MOUSE_MODE_CONFINED
	return Input.MOUSE_MODE_VISIBLE


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_WM_WINDOW_FOCUS_IN, \
				NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_PAUSED, NOTIFICATION_UNPAUSED:
			if hud != null:
				_update_mouse_mode()
		NOTIFICATION_EXIT_TREE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			# The map's height lambda lives in this script but is stored in
			# EntityViews' static: drop it with the match, or it outlives the
			# match (keeping the map alive) and is destroyed at engine teardown
			# after the script that owns its code.
			if map != null:
				EntityViews.height_at = Callable()


# --- HUD callbacks ---

func _on_selection_changed() -> void:
	# Rally is a building's mode; everything else needs units to order.
	if not input_mode.is_normal() and input_mode.mode != InputMode.Mode.RALLY_SET and not selection.is_commandable():
		_cancel_targeting()
	hud.set_selection(selection.ids, selection.active_ids())


func _on_tile_clicked(id: int, shift: bool) -> void:
	selection.click(world.get_entity(id), shift)


func _on_minimap_clicked(at: Vector3, button: int) -> void:
	if button == MOUSE_BUTTON_LEFT:
		if ability_input.is_active():
			_resolve_ability(_entity_at_world(Vector2(at.x, at.z), 1.5), at, Input.is_key_pressed(KEY_SHIFT))
		elif targeting.is_empty():
			camera_rig.focus(at)
		else:
			_resolve_target(_entity_at_world(Vector2(at.x, at.z), 1.5), at, Input.is_key_pressed(KEY_SHIFT))
	elif button == MOUSE_BUTTON_RIGHT:
		_smart_command(_entity_at_world(Vector2(at.x, at.z), 1.5), at, Input.is_key_pressed(KEY_SHIFT))


# --- Picking ---

## Entity drawn under the cursor. Picks in screen space against each
## entity's silhouette (its footprint plus model height), because the camera
## is angled: a click on a tall building's roof or a unit's back hits the
## ground well behind it. Units win over buildings they stand in front of.
func _entity_at(screen_pos: Vector2) -> Entity:
	var cam: Camera3D = camera_rig.camera
	# Things far off screen project to huge, meaningless coordinates near the
	# camera plane; only consider what is (nearly) in view.
	var view := get_viewport().get_visible_rect().grow(200.0)
	var best: Entity = null
	var best_score := INF
	for e in world.entities():
		if e.hidden:
			continue
		var pos: Variant = views.interpolated_position(e.id)
		if pos == null or cam.is_position_behind(pos) or not view.has_point(cam.unproject_position(pos)):
			continue
		var r: float = Fixed.to_float(e.radius)
		var top: Variant = views.bar_anchor(e.id)
		var h: float = clampf((top.y - pos.y) * 0.8 if top != null else r, 0.2, 12.0)
		var base_px := cam.unproject_position(pos)
		var top_px := cam.unproject_position(pos + Vector3(0, h, 0))
		var r_px := base_px.distance_to(cam.unproject_position(pos + cam.global_basis.x * r))
		var reach := r_px + PICK_SLACK_PX
		var d := screen_pos.distance_to(Geometry2D.get_closest_point_to_segment(screen_pos, base_px, top_px))
		if d > reach:
			continue
		var score := d / reach + (1.0 if e.kind != Entity.Kind.UNIT else 0.0)
		if score < best_score:
			best = e
			best_score = score
	return best


## Entity whose footprint (plus `slack`) contains the point, preferring the one
## the point is most centred on so small units win over big buildings behind.
func _entity_at_world(p: Vector2, slack: float) -> Entity:
	var best: Entity = null
	var best_score := INF
	for e in world.entities():
		if e.hidden or views.is_fogged(e.id):
			continue
		var pos: Vector3 = views.interpolated_position(e.id) if views.interpolated_position(e.id) != null \
			else EntityViews.to_3d(e.position)
		var reach := Fixed.to_float(e.radius) + slack
		var d := p.distance_to(Vector2(pos.x, pos.z))
		if d <= reach and d / reach < best_score:
			best = e
			best_score = d / reach
	return best


func _entities_in_rect(rect: Rect2) -> Array[Entity]:
	var out: Array[Entity] = []
	var cam: Camera3D = camera_rig.camera
	for e in world.entities():
		var pos: Variant = views.interpolated_position(e.id)
		if e.hidden or pos == null or cam.is_position_behind(pos):
			continue
		if rect.has_point(cam.unproject_position(pos)):
			out.append(e)
	return out


func _on_screen_entities() -> Array[Entity]:
	var vp := get_viewport().get_visible_rect()
	var out: Array[Entity] = []
	for e in _entities_in_rect(vp):
		if not hud.is_over_hud(camera_rig.camera.unproject_position(views.interpolated_position(e.id))):
			out.append(e)
	return out
