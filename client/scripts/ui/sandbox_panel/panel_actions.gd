## Public actions (one per control) for sandbox_panel.gd.
extends "res://scripts/ui/sandbox_panel/panel_base.gd"


# --- Actions (one per control) ---

func _issue(c: Command) -> void:
	game.world.issue(c)


func _now() -> int:
	return game.world.tick


func add_resources(amount := 1000) -> void:
	_issue(Command.debug_resources(_now(), game.LOCAL_PLAYER, game.LOCAL_PLAYER, amount))
	_say("+%d of every resource" % amount)


func set_unlimited(on: bool) -> void:
	_issue(Command.debug_unlimited(_now(), game.LOCAL_PLAYER, game.LOCAL_PLAYER, on))


func set_instant_build(on: bool) -> void:
	_issue(Command.debug_instant_build(_now(), game.LOCAL_PLAYER, on))


func set_instant_mutation(on: bool) -> void:
	_issue(Command.debug_instant_mutation(_now(), game.LOCAL_PLAYER, on))


func set_speed(mult: int) -> void:
	game.speed_mult = mult
	for b in speed_buttons:
		b.button_pressed = b.text == "x%d" % mult


func set_paused(on: bool) -> void:
	game.sim_paused = on
	if pause_check != null:
		pause_check.set_pressed_no_signal(on)


func step_once() -> void:
	set_paused(true)
	game._step_sim()


## Spawns the picked list entry for the picked owner at `ground` (world x, z).
func spawn_at(ground: Vector2, type_id := "", owner_id := 999, count := 0) -> void:
	if type_id.is_empty():
		type_id = picked_id()
	if type_id.is_empty():
		_say("Pick something to spawn first")
		return
	if owner_id == 999:
		owner_id = OWNERS[owner_pick.selected][1]
	if count <= 0:
		count = int(count_spin.value)
	var pos := Vector2i(Fixed.from_float(ground.x), Fixed.from_float(ground.y))
	_issue(Command.debug_spawn(_now(), game.LOCAL_PLAYER, type_id, owner_id, pos, count))
	_say("Spawned %d x %s" % [count, type_id])


func picked_id() -> String:
	var sel := list.get_selected_items()
	return _shown[sel[0]]["id"] if not sel.is_empty() else ""


## Selects `id` in the list (clearing the search); false if it is not listed.
func select_id(id: String) -> bool:
	search.text = ""
	refresh_list()
	for i in _shown.size():
		if _shown[i]["id"] == id:
			list.select(i)
			list.ensure_current_is_visible()
			return true
	return false


func arm_spawn() -> void:
	armed = not picked_id().is_empty()
	_say("Click the ground to spawn (Shift: keep placing, right-click: stop)" if armed else
		"Pick something to spawn first")


## World click while armed (game.gd routes it here). Returns true if used.
func on_world_click(ground: Variant, shift: bool) -> bool:
	if not armed or ground == null:
		return false
	spawn_at(Vector2(ground.x, ground.z))
	armed = shift
	return true


func _selected_hero() -> Entity:
	for id: int in game.selection.ids:
		var e: Entity = game.world.get_entity(id)
		if e != null and game.world.heroes.is_hero(e):
			return e
	return null


func set_hero_level(level: int) -> void:
	var h := _selected_hero()
	if h == null:
		_say("Select a hero first")
		return
	_issue(Command.debug_hero_level(_now(), game.LOCAL_PLAYER, h.id, level))


func give_skill_points(points := 1) -> void:
	var h := _selected_hero()
	if h == null:
		_say("Select a hero first")
		return
	_issue(Command.debug_skill_points(_now(), game.LOCAL_PLAYER, h.id, points))


func heal_all() -> void:
	_issue(Command.debug_heal_all(_now(), game.LOCAL_PLAYER))


func kill_selected() -> void:
	_issue(Command.debug_kill(_now(), game.LOCAL_PLAYER, game.selection.ids.duplicate()))


func remove_selected() -> void:
	_issue(Command.debug_remove(_now(), game.LOCAL_PLAYER, game.selection.ids.duplicate()))


func set_god(on: bool) -> void:
	if game.selection.ids.is_empty():
		_say("Select units first")
		return
	_issue(Command.debug_god(_now(), game.LOCAL_PLAYER, game.selection.ids.duplicate(), on))
	_say("God mode %s for %d selected" % ["on" if on else "off", game.selection.ids.size()])


func clear_enemy() -> void:
	_issue(Command.debug_clear_enemy(_now(), game.LOCAL_PLAYER))


func set_ai(on: bool) -> void:
	game.ai_enabled = on


func set_passive(on: bool) -> void:
	_issue(Command.debug_passive(_now(), game.LOCAL_PLAYER, game.AI_PLAYER, on))


## Fog belongs to the fog-of-war system: the button does what F7 / the
## minimap eye do (game.toggle_fog, which issues Command.set_fog), so the
## sandbox has no fog switch of its own.
func fog_available() -> bool:
	return game.get("fog") != null


func toggle_fog() -> void:
	if fog_available():
		game.toggle_fog()


func toggle_collision() -> void:
	game.collision_overlay.visible = not game.collision_overlay.visible


func reset_arena() -> void:
	game.restart_arena({})


func save_snapshot(path := SNAPSHOT_PATH) -> Error:
	var snap: Dictionary = game.world.debug.snapshot(game.arena_setup())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		_say("Could not save the snapshot (%s)" % error_string(FileAccess.get_open_error()))
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(snap))
	_say("Snapshot saved at %d:%02d" % [_now() / 20 / 60, _now() / 20 % 60])
	return OK


func load_snapshot(path := SNAPSHOT_PATH) -> void:
	if not FileAccess.file_exists(path):
		_say("No snapshot saved yet")
		return
	var snap: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not snap is Dictionary:
		_say("Snapshot file is damaged")
		return
	game.restart_arena(snap)


func _say(text: String) -> void:
	if status != null:
		status.text = text
