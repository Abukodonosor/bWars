## World input for game.gd: clicks, box select, hotkeys and control groups.
extends RefCounted

const Game = preload("res://scripts/game.gd")
const Entity = preload("res://sim/entity.gd")
const GameData = preload("res://sim/game_data.gd")
const World = preload("res://sim/world.gd")
const Selection = preload("res://scripts/selection.gd")
const GameActions = preload("res://scripts/game_actions.gd")
const EntityViews = preload("res://scripts/entity_views.gd")
const AbilityInput = preload("res://scripts/ability_input.gd")
const FogSettings = preload("res://scripts/fog/fog_settings.gd")
const EvolutionTreeView = preload("res://scripts/ui/evolution_tree_view.gd")
const SandboxPanel = preload("res://scripts/ui/sandbox_panel.gd")
const DemoTourPlayer = preload("res://scripts/demo_tour_player.gd")

## Drag distance (px) before a left click becomes a box select.
const DRAG_THRESHOLD := 6.0
## Second press of a group key within this time centres the camera on it.
const GROUP_DOUBLE_TAP := 0.35

## The match (game.gd).
var g: Node3D
var extra: RefCounted

var _drag_start := Vector2.ZERO
## Ground point under the box's start corner: the camera may edge-scroll
## while the box is dragged, and the corner stays on the same spot.
var _drag_start_ground: Variant = null
var _dragging := false
var _last_group_key := 0
var _last_group_time := -1.0
var sandbox_panel: SandboxPanel:
	get: return g.sandbox_panel
var tour_player: DemoTourPlayer:
	get: return g.tour_player
var world: World:
	get: return g.world
var selection: Selection:
	get: return g.selection
var targeting: String:
	get: return g.targeting
var placing: String:
	get: return g.placing
var evolution_view: EvolutionTreeView:
	get: return g.evolution_view
var evolve_panel: Control:
	get: return g.evolve_panel
var tech_map: Control:
	get: return g.tech_map
var _idle_key_time: float:
	get: return g._idle_key_time
	set(value): g._idle_key_time = value
var _pointer: Vector2:
	get: return g._pointer
	set(value): g._pointer = value
var _mode_frame: int:
	get: return g._mode_frame
var actions: GameActions:
	get: return g.actions
var camera_rig: Node3D:
	get: return g.camera_rig
var hud: CanvasLayer:
	get: return g.hud
var ability_input: AbilityInput:
	get: return g.ability_input
var pause_menu: Control:
	get: return g.pause_menu


func _init(game: Node3D) -> void:
	g = game
	extra = preload("res://scripts/game/game_input_extra.gd").new(game)


func unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if hud.is_over_hud(mb.position):
			return
		# The click that pressed a HUD button (which armed a mode) is never
		# also a world click.
		if Engine.get_process_frames() == _mode_frame or tour_player != null:
			g.get_viewport().set_input_as_handled()
			return
		if extra.mouse(mb):   # force attack, follow, double right-click
			g.get_viewport().set_input_as_handled()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT and sandbox_panel != null \
				and sandbox_panel.on_world_click(camera_rig.screen_to_ground(mb.position), mb.shift_pressed):
			g.get_viewport().set_input_as_handled()
			return
		if mb.button_index == MOUSE_BUTTON_RIGHT and sandbox_panel != null and sandbox_panel.armed:
			sandbox_panel.armed = false
			g.get_viewport().set_input_as_handled()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.ctrl_pressed and g.game_orders._remove_route_mark(mb.position):
			g.get_viewport().set_input_as_handled()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if not placing.is_empty():
				g.game_orders._place_building(mb.position, mb.shift_pressed)
			elif ability_input.is_active():
				g.game_orders._resolve_ability(g.game_picking._entity_at(mb.position), camera_rig.screen_to_ground(mb.position), mb.shift_pressed)
			elif not targeting.is_empty():
				g.game_orders._resolve_target(g.game_picking._entity_at(mb.position), camera_rig.screen_to_ground(mb.position), mb.shift_pressed)
			elif mb.double_click:
				selection.select_same_type(g.game_picking._entity_at(mb.position), g.game_picking._on_screen_entities(), mb.shift_pressed)
			else:
				_drag_start = mb.position
				_drag_start_ground = camera_rig.screen_to_ground(mb.position)
				_dragging = true
			g.get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			if not targeting.is_empty() or not placing.is_empty() or ability_input.is_active():
				g.game_orders._cancel_targeting()
			else:
				g.game_orders._right_click(mb.position, mb.shift_pressed)
			g.get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		if _handle_key(event as InputEventKey):
			g.get_viewport().set_input_as_handled()


## Drag tracking lives in _input so a release over the HUD still ends the box.
func input(event: InputEvent) -> void:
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
		selection.box(g.game_picking._entities_in_rect(rect), shift)
		return
	var hit: Entity = g.game_picking._entity_at(release_pos)
	if ctrl and hit != null:
		selection.select_same_type(hit, g.game_picking._on_screen_entities(), shift)
	else:
		selection.click(hit, shift)


func _handle_key(k: InputEventKey) -> bool:
	var code := k.physical_keycode
	if tour_player != null:
		# The tour is non-interactive: Esc skips back to the menu.
		if code == KEY_ESCAPE:
			g._back_to_menu()
		return true
	if extra.key(k):   # Ctrl+A, Esc on a site, Backspace on a queue
		return true
	if sandbox_panel != null and k.ctrl_pressed and k.shift_pressed:
		if code == KEY_D:
			sandbox_panel.toggle()
			return true
		if code == KEY_S:
			g.sandbox_spawn_at_pointer()
			return true
	if code >= KEY_1 and code <= KEY_9:
		_group_key(code - KEY_0, k.ctrl_pressed, k.shift_pressed)
		return true
	if evolution_view != null and evolution_view.is_open() and (code == KEY_ESCAPE or code == KEY_T):
		evolution_view.close_panel()
		return true
	if tech_map != null and tech_map.is_open() and (code == KEY_ESCAPE or code == KEY_T):
		tech_map.close_panel()
		return true
	if evolve_panel != null and evolve_panel.is_open() and code == KEY_ESCAPE:
		evolve_panel.set_open(false)
		return true
	if code == KEY_ESCAPE and (not targeting.is_empty() or not placing.is_empty() or ability_input.is_active()):
		g.game_orders._cancel_targeting()
		return true
	if code >= KEY_F1 and code <= KEY_F3:
		# WC3: F1/F2/F3 select hero 1/2/3; a quick second press centres on it.
		var n := code - KEY_F1
		var tag := -1 - n
		g.game_orders._select_hero(hud.hero_panel.hero_id(n), _last_group_key == tag and \
			Time.get_ticks_msec() / 1000.0 - _last_group_time < GROUP_DOUBLE_TAP)
		_last_group_key = tag
		_last_group_time = Time.get_ticks_msec() / 1000.0
		return true
	if code == FogSettings.TOGGLE_KEY:
		g.toggle_fog()
		return true
	# On a card sub-page (Build, Mutate) its letters win over spell keys: E is
	# the Evolution Spire there even for a worker whose heal is on E.
	if hud.command_card.page() != "main" and not k.ctrl_pressed and hud.command_card.handle_hotkey(k.keycode):
		return true
	if selection.is_commandable() and hud.ability_bar.handle_hotkey(k.keycode, k.ctrl_pressed):
		return true
	if code == KEY_Y and k.ctrl_pressed:
		actions.clear_rally()
		return true
	if code == KEY_F8:
		# A second press soon after (or Shift) takes all idle workers.
		var now := Time.get_ticks_msec() / 1000.0
		if k.shift_pressed or now - _idle_key_time < GROUP_DOUBLE_TAP:
			g.game_frame.select_all_idle_workers()
		else:
			g.game_frame.select_next_idle_worker()
		_idle_key_time = now
		return true
	# Help is F12: F9 is the collision debug overlay, F10 the FPS overlay.
	if code == KEY_F12:
		hud.help_panel.toggle()
		return true
	# F10 belongs to the graphics FPS overlay.
	if code == KEY_ESCAPE and k.shift_pressed:
		g._back_to_menu()
		return true
	if selection.is_commandable():
		if hud.command_card.handle_hotkey(k.keycode):
			return true
	# Buildings selected: their card (train buttons) answers hotkeys too.
	elif not selection.ids.is_empty() and hud.command_card.handle_hotkey(k.keycode):
		return true
	# E when the card and spells do not use it: the Evolve side panel.
	if code == KEY_E and evolve_panel != null:
		evolve_panel.toggle()
		return true
	# T when the card does not use it: the Evolution Tree; Shift+T the Race Tech Map.
	if code == KEY_T:
		if k.shift_pressed and tech_map != null:
			tech_map.toggle()
		else:
			g.game_ui._toggle_evolution_tree()
		return true
	# Esc with nothing left to cancel: the pause menu (not over the end screen).
	if code == KEY_ESCAPE and pause_menu != null and not hud.end_screen.visible:
		pause_menu.open()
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
