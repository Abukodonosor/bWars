## Root of the in-game HUD. Owns layout and forwards between the game and the
## HUD widgets; it reads the World but never writes to it.
extends CanvasLayer

const World = preload("res://sim/world.gd")
const AbilityBar = preload("ability_bar.gd")
const HeroPanel = preload("hero_panel.gd")

## Re-emitted from the command card: "move" | "stop" | "gather" | "mutate".
signal action_pressed(action: String, arg: String)
signal tile_clicked(id: int, shift: bool)
signal minimap_ground_clicked(world_pos: Vector3, button: int)
signal minimap_focus_requested(world_pos: Vector3)
## Top-bar Menu button (same as Shift+Esc).
signal menu_pressed

var world: World
var local_player := 0

## Hero / ability widgets (Agent K), built in code so hud.tscn stays untouched.
var ability_bar: AbilityBar
var hero_panel: HeroPanel

var _message_time := 0.0
var _card_refresh := 0.0

@onready var health_bars: Control = %HealthBars
@onready var selection_box: Panel = %SelectionBox
@onready var food_label: Label = %FoodValue
@onready var minerals_label: Label = %MineralsValue
@onready var supply_label: Label = %SupplyValue
@onready var clock_label: Label = %ClockValue
@onready var message_label: Label = %Message
@onready var minimap: Control = %Minimap
@onready var selection_panel: HBoxContainer = %SelectionPanel
@onready var command_card: GridContainer = %CommandCard
@onready var group_bar: HBoxContainer = %GroupBar
@onready var targeting_hint: Label = %TargetingHint
@onready var end_screen: Control = %EndScreen

const IncomeTracker = preload("res://scripts/income_tracker.gd")
const HelpPanel = preload("help_panel.gd")
const IdleWorkerButton = preload("idle_worker_button.gd")
const Hotkeys = preload("hotkeys.gd")
## Left edge: hero avatars, then the idle-worker button.
var left_column: VBoxContainer
var idle_button: Control
## F12 help: controls and glossary (pauses the match while open).
var help_panel: Control
## Fed by game.gd from "deposited" events; shown as "+N/min" in the top bar.
var income := IncomeTracker.new()
var food_income: Label
var minerals_income: Label
var _income_refresh := 0.0

const MESSAGE_COLOR := Color(1, 0.82, 0.48)
const ERROR_COLOR := Color("ff5a48")


## WC3 bottom HUD: three framed panels, not a bar across the screen. The
## centre frame (portrait, stats, spells, evolutions) takes this share of
## the screen width, never less than its content and never under the
## minimap or the command card in the corners.
const CENTRE_SHARE := 0.6
const FRAME_GAP := 12.0


func layout_bottom() -> void:
	var vp := ($Root as Control).get_viewport_rect().size
	var frame: Control = %SelectionFrame
	# Centred on the screen: the narrower side gap decides the room.
	var half := minf(vp.x / 2.0 - %MinimapFrame.get_global_rect().end.x, %CardFrame.get_global_rect().position.x - vp.x / 2.0)
	var room: float = (half - FRAME_GAP) * 2.0
	var want := vp.x * CENTRE_SHARE
	var w := maxf(frame.get_combined_minimum_size().x, minf(want, room))
	frame.offset_left = -w / 2.0
	frame.offset_right = w / 2.0


func _ready() -> void:
	get_viewport().size_changed.connect(layout_bottom)
	layout_bottom.call_deferred()
	# Spell out each resource next to its icon and number: new players should
	# never have to guess which counter is minerals.
	for pair in [["FoodValue", "Food"], ["MineralsValue", "Minerals"], ["SupplyValue", "Supply"]]:
		var value: Label = get_node("%" + pair[0])
		value.add_theme_font_size_override("font_size", 21)
		value.custom_minimum_size.x = 0
		var caption := Label.new()
		caption.name = pair[1] + "Caption"
		caption.text = pair[1]
		caption.theme_type_variation = &"MutedLabel"
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var row := value.get_parent()
		row.add_child(caption)
		row.move_child(caption, value.get_index())
		value.custom_minimum_size.x = 58 if pair[0] != "SupplyValue" else 70
		if pair[0] != "SupplyValue":
			var rate := Label.new()
			rate.name = pair[1] + "Income"
			rate.theme_type_variation = &"MutedLabel"
			rate.tooltip_text = "%s gathered per minute (last minute) plus building income" % pair[1]
			rate.mouse_filter = Control.MOUSE_FILTER_PASS
			rate.custom_minimum_size.x = 64
			row.add_child(rate)
			row.move_child(rate, value.get_index() + 1)
			if pair[0] == "FoodValue":
				food_income = rate
			else:
				minerals_income = rate
	_build_clock_bar()
	help_panel = HelpPanel.new()
	help_panel.name = "HelpPanel"
	$Root.add_child(help_panel)
	var help_button := Button.new()
	help_button.name = "HelpButton"
	help_button.text = "?"
	help_button.tooltip_text = "Help and glossary (F12)"
	help_button.focus_mode = Control.FOCUS_NONE
	help_button.pressed.connect(func() -> void: help_panel.toggle())
	%TopBar.get_node("Row").add_child(help_button)
	var menu_button := Button.new()
	menu_button.name = "MenuButton"
	menu_button.text = "Menu"
	menu_button.tooltip_text = "Back to the main menu (Shift+Esc)"
	menu_button.focus_mode = Control.FOCUS_NONE
	menu_button.pressed.connect(func() -> void: menu_pressed.emit())
	%TopBar.get_node("Row").add_child(menu_button)


## Day/night clock, top centre (WC3), split out of the resource bar.
var clock_bar: PanelContainer
var day_label: Label


func _build_clock_bar() -> void:
	clock_bar = PanelContainer.new()
	clock_bar.name = "ClockBar"
	clock_bar.theme_type_variation = &"TopBarPanel"
	clock_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	clock_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	clock_bar.offset_left = -80
	clock_bar.offset_right = 80
	clock_bar.offset_bottom = 46
	clock_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	$Root.add_child(clock_bar)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	clock_bar.add_child(row)
	var icon: Control = %TopBar.get_node("Row/ClockIcon")
	icon.reparent(row, false)
	clock_label.reparent(row, false)
	day_label = Label.new()
	day_label.name = "DayNight"
	day_label.theme_type_variation = &"MutedLabel"
	row.add_child(day_label)
	var sep: Node = %TopBar.get_node_or_null("Row/Sep")
	if sep != null:
		sep.queue_free()


## "Day" / "Night" when the world has a day/night cycle (duck-typed: the
## cycle lands separately), else empty.
func _update_day_night() -> void:
	if world.has_method("is_night"):
		day_label.text = "Night" if world.is_night() else "Day"
	else:
		day_label.text = ""


func setup(sim_world: World, player: int, views: Node3D, camera_rig: Node3D) -> void:
	world = sim_world
	local_player = player
	health_bars.world = world
	health_bars.local_player = player
	help_panel.world = world
	health_bars.views = views
	health_bars.camera = camera_rig.camera
	minimap.world = world
	minimap.camera_rig = camera_rig
	minimap.local_player = player
	minimap.map_rect = camera_rig.bounds
	selection_panel.world = world
	selection_panel.local_player = player
	command_card.world = world
	command_card.local_player = player
	command_card.action_pressed.connect(func(a: String, arg: String) -> void: action_pressed.emit(a, arg))
	selection_panel.tile_clicked.connect(func(id: int, shift: bool) -> void: tile_clicked.emit(id, shift))
	selection_panel.evolution_pressed.connect(func(mid: String) -> void: action_pressed.emit("mutate", mid))
	selection_panel.evolution_denied.connect(show_error)
	minimap.ground_clicked.connect(func(p: Vector3, b: int) -> void: minimap_ground_clicked.emit(p, b))
	minimap.camera_focus_requested.connect(func(p: Vector3) -> void: minimap_focus_requested.emit(p))
	_add_hero_widgets()


func _add_hero_widgets() -> void:
	ability_bar = AbilityBar.new()
	ability_bar.name = "AbilityBar"
	ability_bar.world = world
	ability_bar.local_player = local_player
	# Spells sit in the centre panel beside the stats (portrait, stats,
	# spells); the command card keeps only orders and production.
	selection_panel.spell_area.add_child(ability_bar)
	ability_bar.dock()
	hero_panel = HeroPanel.new()
	hero_panel.name = "HeroPanel"
	hero_panel.world = world
	hero_panel.local_player = local_player
	# WC3: hero avatars in a column on the left edge, under the top bar,
	# then the idle-worker button.
	hero_panel.compact = true
	left_column = VBoxContainer.new()
	left_column.name = "LeftColumn"
	left_column.position = Vector2(8, 56)
	left_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_column.add_theme_constant_override("separation", 8)
	$Root.add_child(left_column)
	left_column.add_child(hero_panel)
	idle_button = IdleWorkerButton.new()
	idle_button.name = "IdleWorkers"
	idle_button.hotkey = Hotkeys.IDLE_WORKERS
	left_column.add_child(idle_button)


func set_selection(ids: Array[int], active: Array[int]) -> void:
	health_bars.selected = ids
	minimap.selected = ids
	command_card.selected = ids
	command_card.active = active
	if ability_bar != null:
		ability_bar.set_active(active)
		hero_panel.selected = ids
	command_card.show_main_page()
	selection_panel.set_selection(ids, active)


func set_groups(groups: Dictionary) -> void:
	for i in group_bar.get_child_count():
		var slot: Label = group_bar.get_child(i)
		var n := i + 1
		var count: int = groups.get(n, []).size()
		slot.visible = count > 0
		slot.text = "%d · %d" % [n, count]


func show_message(text: String, seconds: float = 3.0) -> void:
	if world != null and world.game_over:
		return
	message_label.text = text
	message_label.visible = true
	message_label.add_theme_color_override("font_color", MESSAGE_COLOR)
	_message_time = seconds


## Red notice for refused actions ("Not enough minerals", "Supply is full").
func show_error(text: String) -> void:
	show_message(text, 3.0)
	message_label.add_theme_color_override("font_color", ERROR_COLOR)


func last_message() -> String:
	return message_label.text if message_label.visible else ""


## Fraction of the screen height at the centre of the ground left visible
## between the top bar and the bottom HUD; the camera focuses there.
func free_view_center_y() -> float:
	var h := ($Root as Control).get_viewport_rect().size.y
	var top: float = %TopBar.get_global_rect().end.y
	var bottom: float = minf(%SelectionFrame.get_global_rect().position.y,
		minf(%MinimapFrame.get_global_rect().position.y, %CardFrame.get_global_rect().position.y))
	return clampf((top + bottom) / 2.0 / h, 0.2, 0.5) if h > 0.0 else 0.5


func set_targeting(text: String) -> void:
	targeting_hint.text = text
	targeting_hint.visible = not text.is_empty()


func set_drag_rect(rect: Rect2, visible_now: bool) -> void:
	selection_box.visible = visible_now
	selection_box.position = rect.position
	selection_box.size = rect.size


func _process(delta: float) -> void:
	if world == null:
		return
	var res: Dictionary = world.players[local_player]
	food_label.text = str(res.get("food", 0))
	minerals_label.text = str(res.get("minerals", 0))
	var used := world.supply_used(local_player)
	var cap := world.supply_cap(local_player)
	supply_label.text = "%d / %d" % [used, cap]
	supply_label.add_theme_color_override("font_color", Color("e8473a") if used > cap else Color("f2dcae"))
	var secs := world.tick / World.TICK_RATE
	clock_label.text = "%02d:%02d" % [secs / 60, secs % 60]
	_update_day_night()
	selection_panel.update_values()
	_income_refresh -= delta
	if _income_refresh <= 0.0:
		_income_refresh = 1.0
		var per_min := income.per_minute(world, local_player)
		food_income.text = "+%d/min" % per_min["food"] if per_min.get("food", 0) > 0 else ""
		minerals_income.text = "+%d/min" % per_min["minerals"] if per_min.get("minerals", 0) > 0 else ""
	# Affordability changes as resources tick in; refresh the card a few times a second.
	_card_refresh -= delta
	if _card_refresh <= 0.0:
		_card_refresh = 0.25
		command_card.refresh()
	if _message_time > 0.0:
		_message_time -= delta
		message_label.modulate.a = clampf(_message_time, 0.0, 1.0)
		if _message_time <= 0.0:
			message_label.visible = false


## True if the screen point is over an opaque HUD panel (so world clicks there
## are ignored even when an event slips past GUI handling).
func is_over_hud(screen_pos: Vector2) -> bool:
	for n: Control in [%MinimapFrame, %SelectionFrame, %CardFrame, %TopBar, clock_bar, hero_panel, idle_button]:
		if n != null and n.is_visible_in_tree() and n.get_global_rect().has_point(screen_pos):
			return true
	return false
