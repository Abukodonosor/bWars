## Match controller: owns the sim World, steps it at the fixed tick rate, and
## routes player input (world clicks, hotkeys, HUD actions) through the
## Selection model and Orders builder into sim Commands. It never writes to sim
## entities (architecture rule: the client reads state and sends Commands).
## Launch options: see scripts/game/game_start.gd.
extends Node3D

# The match is split by concern (scripts/game/); this file holds the state
# and the entry points engine callbacks, other scripts and tests call.
const GameStart = preload("res://scripts/game/game_start.gd")
const GameBuild = preload("res://scripts/game/game_build.gd")
const GameUi = preload("res://scripts/game/game_ui.gd")
const GameFrame = preload("res://scripts/game/game_frame.gd")
const GameEvents = preload("res://scripts/game/game_events.gd")
const GameInput = preload("res://scripts/game/game_input.gd")
const GameOrders = preload("res://scripts/game/game_orders.gd")
const GamePicking = preload("res://scripts/game/game_picking.gd")
const GameDemo = preload("res://scripts/game/game_demo.gd")
const MatchEnd = preload("res://scripts/game/match_end.gd")
const GameData = preload("res://sim/game_data.gd")
const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Command = preload("res://sim/command.gd")
const Fixed = preload("res://sim/fixed.gd")
const Selection = preload("res://scripts/selection.gd")
const Orders = preload("res://scripts/orders.gd")
## Tests and tools reach these through the game node (g.AbilityOrders).
const AbilityOrders = preload("res://scripts/ability_orders.gd")
const GameActions = preload("res://scripts/game_actions.gd")
const EntityViews = preload("res://scripts/entity_views.gd")
const VfxManager = preload("res://scripts/vfx/vfx_manager.gd")
const SkyCycle = preload("res://scripts/daynight/sky_cycle.gd")
const AbilityInput = preload("res://scripts/ability_input.gd")
const MapData = preload("res://sim/map_data.gd")
const Launcher = preload("res://scripts/match_launcher.gd")
const Settings = preload("res://scripts/settings.gd")
const FogView = preload("res://scripts/fog/fog_view.gd")
const FogButton = preload("res://scripts/fog/fog_button.gd")
const InputMode = preload("res://scripts/ui/input_mode.gd")
const EvolutionTreeView = preload("res://scripts/ui/evolution_tree_view.gd")
const Sandbox = preload("res://sim/sandbox.gd")
const SandboxPanel = preload("res://scripts/ui/sandbox_panel.gd")
const DemoTourPlayer = preload("res://scripts/demo_tour_player.gd")
const Bot = preload("res://sim/ai/bot.gd")

const AI_PLAYER := 1
const MATCH_SEED := 1
const GameSpeed = preload("res://sim/game_speed.gd")
const LOCAL_PLAYER := 0
const MAP_HALF := 60.0
const BASES: Array[Vector2] = [Vector2(-30, -22), Vector2(30, 22)]

## Tests set this to get the deterministic built-in base instead of a map.
static var force_demo := false
## Tests set this instead of real command-line flags (same syntax).
static var test_args: PackedStringArray = []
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
const MOVE_COLOR := Color("4dff5e")

var world: World
var selection: Selection
## Parsed launch options; see the header.
var opts := {"map": "", "you": "ants", "ai": "spiders", "focus": "", "sandbox": false,
	"seed": MATCH_SEED, "no-ai": false, "demo": false, "smartcast": false, "speed": "",
	"fog": "", "no-reveal": false,
	"rules": "",
	"tuning": "",
	"difficulty": "", "personality": "balanced", "arena": false, "tour": false, "spectate": false,
	"bot-log": false, "lobby": ""}
## Game speed (GameSpeed.Speed) and the real seconds between sim ticks. The
## sim steps at a fixed rate from an accumulator, independent of frame rate.
var game_speed: int = GameSpeed.DEFAULT
var tick_seconds := GameSpeed.tick_seconds(GameSpeed.DEFAULT)
## The loaded map, or null in demo mode.
var map: MapData
var ai: Bot
## --spectate (match setup "Two bots"): a second bot plays the local side.
var ai_self: Bot
## Lobby match (--lobby): resolved players (lobby_game.gd) and the one
## round-robin scheduler for all their bots; empty / null for a 1v1.
var lobby: Array = []
var bot_scheduler: RefCounted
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
## Building type being placed with the ghost, or "".
var placing: String:
	get:
		return input_mode.placing()
## Species per player ("" = base faction); picks species-only buildings.
var species: Array[String] = ["", ""]
## Evolution Tree screen (T) and the element picked at a fork building for
## the armed Evolve step ("" = the building's first element).
var evolution_view: EvolutionTreeView
## Evolve side panel (E): talent tree of the selection (evolve_panel.gd).
var evolve_panel: Control
## Race Tech Map (Shift+T): scripts/techmap/techmap_view.gd.
var tech_map: Control
var _mutate_aspect := ""

var _settings: RefCounted
## Hover ring, plate, context cursor, Shift details and range rings.
var hover: Node3D
## Pooled order / target rings.
var target_rings: Node3D
var _idle_key_time := -1.0
## Map creep camp level per creep entity id.
var _creep_levels := {}
var _last_hover_pos := Vector2(-1, -1)
## Last pointer position from motion events (also right under --headless,
## where the viewport has no OS pointer to ask).
var _pointer := Vector2(-1, -1)
## Frame a mode was entered by a button: a world press in that same frame
## is the button's own click, not a placement.
var _mode_frame := -1
## Every card action as one function (game_actions.gd).
var actions := GameActions.new(self)
var game_start := GameStart.new(self)
var game_build := GameBuild.new(self)
var game_ui := GameUi.new(self)
var game_frame := GameFrame.new(self)
var game_events := GameEvents.new(self)
var game_input := GameInput.new(self)
var game_orders := GameOrders.new(self)
var game_picking := GamePicking.new(self)
var game_demo := GameDemo.new(self)
var match_end := MatchEnd.new(self)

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
var stats := {"killed": 0, "lost": 0, "razed": 0, "built": 0, "gathered": 0}
## Esc menu (ui/pause_menu.gd).
var pause_menu: Control

## Changes how fast game time runs (not what happens: the sim tick is fixed),
## and remembers it in user://settings.cfg when `persist`.
func set_game_speed(speed: int, persist: bool = true) -> void:
	game_speed = clampi(speed, 0, GameSpeed.NAMES.size() - 1)
	tick_seconds = GameSpeed.tick_seconds(game_speed)
	if persist:
		Settings.save_speed(game_speed)


static func _fp3(v: Vector3) -> Vector2i:
	return Vector2i(Fixed.from_float(v.x), Fixed.from_float(v.z))


## Card button or its hotkey (both press the same button): one function
## per action in game_actions.gd.
func _on_card_action(action: String, arg: String) -> void:
	actions.dispatch(action, arg)


func enter_build_place(building_id: String) -> void:
	actions.enter_build_place(building_id)


## F7 or the eye button: fog on/off in vs bot and sandbox (instant on screen,
## the sim follows next tick via Command.set_fog), else the vision ring.
func toggle_fog() -> void:
	hud.show_message(fog.toggle(), 2.0)
	fog_button.refresh(fog.button_state())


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
		Launcher.set_args(PackedStringArray(snap["setup"]["args"]))
	else:
		Launcher.set_args(_args)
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
			# The map's height lambda lives in game_start.gd but is stored in
			# EntityViews' static: drop it with the match, or it outlives the
			# match (keeping the map alive) and is destroyed at engine teardown
			# after the script that owns its code.
			if map != null:
				EntityViews.height_at = Callable()


# --- Entry points: engine callbacks, and what other scripts and tests call ---

func _ready() -> void: game_build.build()

func _process(delta: float) -> void: game_frame.process(delta)

func _unhandled_input(event: InputEvent) -> void: game_input.unhandled_input(event)

func _input(event: InputEvent) -> void: game_input.input(event)

func _step_sim() -> void: game_events._step_sim()

func _handle_key(k: InputEventKey) -> bool: return game_input._handle_key(k)

func _update_hover() -> void: game_frame._update_hover()

func _update_idle_workers() -> void: game_frame._update_idle_workers()

func select_next_idle_worker() -> void: game_frame.select_next_idle_worker()

func _issue(cmds: Array[Command], ground: Variant = null, target: Entity = null) -> void: game_orders._issue(cmds, ground, target)

func _smart_command(target: Entity, ground: Variant, shift := false) -> void: game_orders._smart_command(target, ground, shift)

func _cancel_targeting() -> void: game_orders._cancel_targeting()

func _ground_under(e: Entity) -> Vector3: return game_picking._ground_under(e)

func _entity_at(screen_pos: Vector2) -> Entity: return game_picking._entity_at(screen_pos)
