## Demo / Sandbox control panel (Ctrl+Shift+D or the Sandbox button).
##
## Every world-changing action is a Command.debug_* (or an ordinary Command)
## issued to the sim, which only applies them in a sandbox World; the panel
## never writes to entities. Client-only switches (game speed multiplier,
## pause/step, the enemy AI, collision shapes) live on the game node. Each
## button calls a public method so headless tests can drive the panel
## without real input. docs/DEMO.md lists what each control does.
extends PanelContainer

const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")
const Fixed = preload("res://sim/fixed.gd")
const GameData = preload("res://sim/game_data.gd")

const SandboxTools = preload("sandbox_tools.gd")
const SNAPSHOT_PATH := "user://sandbox_snapshot.json"
const OWNERS: Array = [["You", 0], ["Enemy", 1], ["Neutral", -1]]
const SPEEDS: Array[int] = [1, 2, 4]

## The match controller (scripts/game.gd).
var game: Node
## Spawn list rows: {"id", "label", "faction", "kind"}; filtered into `list`.
var entries: Array[Dictionary] = []
## True after "Place": the next left click in the world spawns there.
var armed := false

var search: LineEdit
var list: ItemList
var filter_pick: OptionButton
var owner_pick: OptionButton
var count_spin: SpinBox
var level_spin: SpinBox
var status: Label
var unlimited_check: CheckBox
var build_check: CheckBox
var mutation_check: CheckBox
var pause_check: CheckBox
var ai_check: CheckBox
var passive_check: CheckBox
var fog_button: Button
var speed_buttons: Array[Button] = []
## Zones, carry and combo presets (sandbox_tools.gd); game.gd steps its runner.
var tools: Node
## Filter options: [label, kind ("all" | "faction" | "species"), id].
var _filters: Array = []
var _shown: Array[Dictionary] = []


func _ready() -> void:
	name = "SandboxPanel"
	theme_type_variation = &"HudFrame"
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	position = Vector2(12, 56)
	custom_minimum_size = Vector2(340, 0)
	_build()
	visible = false


func toggle() -> void:
	visible = not visible
	armed = false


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
func spawn_at(ground: Vector2, type_id := "", owner := 999, count := 0) -> void:
	if type_id.is_empty():
		type_id = picked_id()
	if type_id.is_empty():
		_say("Pick something to spawn first")
		return
	if owner == 999:
		owner = OWNERS[owner_pick.selected][1]
	if count <= 0:
		count = int(count_spin.value)
	var pos := Vector2i(Fixed.from_float(ground.x), Fixed.from_float(ground.y))
	_issue(Command.debug_spawn(_now(), game.LOCAL_PLAYER, type_id, owner, pos, count))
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


# --- Spawn list ---

func load_entries(data: GameData) -> void:
	entries.clear()
	for id: String in data.units:
		var u: GameData.UnitDef = data.units[id]
		entries.append({"id": id, "label": "%s%s" % [u.name, " (hero)" if data.heroes.has(id) else ""],
			"faction": u.faction, "kind": "hero" if data.heroes.has(id) else "unit"})
	for id: String in data.buildings:
		var b: GameData.BuildingDef = data.buildings[id]
		entries.append({"id": id, "label": "%s (building)" % b.name, "faction": b.faction, "kind": "building"})
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["faction"] + a["label"] < b["faction"] + b["label"])
	_filters = [["All", "all", ""]]
	var fids := data.factions.keys()
	fids.sort()
	for f: String in fids:
		_filters.append([(data.factions[f] as GameData.FactionDef).name, "faction", f])
	var sids := data.species.keys()
	sids.sort()
	for s: String in sids:
		_filters.append(["  %s" % s.capitalize(), "species", s])
	filter_pick.clear()
	for f: Array in _filters:
		filter_pick.add_item(f[0])
	refresh_list()


## Entries passing the search text and the faction / species filter.
func filtered(text: String, filter_index: int) -> Array[Dictionary]:
	var data: GameData = game.world.data
	var f: Array = _filters[clampi(filter_index, 0, _filters.size() - 1)] if not _filters.is_empty() else ["All", "all", ""]
	var out: Array[Dictionary] = []
	var q := text.strip_edges().to_lower()
	for e: Dictionary in entries:
		if not q.is_empty() and not (e["label"].to_lower().contains(q) or e["id"].contains(q)):
			continue
		var only: Array = data.species_only.get(e["id"], [])
		match f[1]:
			"faction":
				if e["faction"] != f[2] or not only.is_empty():
					continue
			"species":
				if e["faction"] != data.species[f[2]] or (not only.is_empty() and not only.has(f[2])):
					continue
		out.append(e)
	return out


func refresh_list() -> void:
	_shown = filtered(search.text, filter_pick.selected)
	list.clear()
	for e in _shown:
		list.add_item("%s   [%s]" % [e["label"], e["id"]])
	if not _shown.is_empty():
		list.select(0)


# --- Layout ---

func _build() -> void:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(330, 560)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 4)
	scroll.add_child(col)
	var title := Label.new()
	title.text = "Sandbox   (Ctrl+Shift+D)"
	title.add_theme_font_size_override("font_size", 18)
	col.add_child(title)
	status = Label.new()
	status.theme_type_variation = &"MutedLabel"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.x = 200
	status.text = "Debug tools: only in Demo / Sandbox."
	col.add_child(status)

	_heading(col, "Economy and time")
	var r := _row(col)
	_btn(r, "+1000", func() -> void: add_resources(1000))
	unlimited_check = _check(r, "Unlimited", set_unlimited)
	r = _row(col)
	build_check = _check(r, "Instant build", set_instant_build)
	mutation_check = _check(r, "Instant mutation", set_instant_mutation)
	r = _row(col)
	for m in SPEEDS:
		var b := _btn(r, "x%d" % m, func() -> void: set_speed(m))
		b.toggle_mode = true
		b.button_pressed = m == 1
		speed_buttons.append(b)
	pause_check = _check(r, "Pause", set_paused)
	_btn(r, "Step", step_once)

	_heading(col, "Spawn")
	search = LineEdit.new()
	search.placeholder_text = "Search units, heroes, buildings"
	search.text_changed.connect(func(_t: String) -> void: refresh_list())
	col.add_child(search)
	r = _row(col)
	filter_pick = OptionButton.new()
	filter_pick.tooltip_text = "Faction or species"
	filter_pick.item_selected.connect(func(_i: int) -> void: refresh_list())
	r.add_child(filter_pick)
	owner_pick = OptionButton.new()
	for o: Array in OWNERS:
		owner_pick.add_item(o[0])
	r.add_child(owner_pick)
	count_spin = SpinBox.new()
	count_spin.min_value = 1
	count_spin.max_value = 50
	count_spin.value = 1
	count_spin.tooltip_text = "How many"
	r.add_child(count_spin)
	list = ItemList.new()
	list.custom_minimum_size = Vector2(310, 150)
	col.add_child(list)
	r = _row(col)
	_btn(r, "Place (click ground)", arm_spawn)
	_btn(r, "At cursor (Ctrl+Shift+S)", func() -> void: game.sandbox_spawn_at_pointer())

	_heading(col, "Heroes and selection")
	r = _row(col)
	level_spin = SpinBox.new()
	level_spin.min_value = 1
	level_spin.max_value = 10
	level_spin.value = 6
	r.add_child(level_spin)
	_btn(r, "Set level", func() -> void: set_hero_level(int(level_spin.value)))
	_btn(r, "+1 skill point", func() -> void: give_skill_points(1))
	r = _row(col)
	_btn(r, "Heal all", heal_all)
	_btn(r, "Kill sel.", kill_selected)
	_btn(r, "Remove sel.", remove_selected)
	r = _row(col)
	_btn(r, "God on", func() -> void: set_god(true))
	_btn(r, "God off", func() -> void: set_god(false))
	_btn(r, "Clear enemy", clear_enemy)

	_heading(col, "Enemy and view")
	r = _row(col)
	ai_check = _check(r, "Enemy AI", set_ai)
	passive_check = _check(r, "Passive dummies", set_passive)
	r = _row(col)
	fog_button = _btn(r, "Fog on/off", toggle_fog)
	fog_button.disabled = not fog_available()
	fog_button.tooltip_text = "Reveal / restore fog of war" if fog_available() else "Fog of war is not on this build yet"
	_btn(r, "Collision (F9)", toggle_collision)

	_heading(col, "Arena")
	r = _row(col)
	_btn(r, "Reset", reset_arena)
	_btn(r, "Save snapshot", func() -> void: save_snapshot())
	_btn(r, "Load snapshot", func() -> void: load_snapshot())
	tools = SandboxTools.new()
	tools.panel = self
	col.add_child(tools)


## Mirrors the game's current switches into the checkboxes (no signals).
func sync_from_game() -> void:
	ai_check.set_pressed_no_signal(game.ai_enabled)
	pause_check.set_pressed_no_signal(game.sim_paused)
	var dbg = game.world.debug
	if dbg != null:
		unlimited_check.set_pressed_no_signal(dbg.unlimited.has(game.LOCAL_PLAYER))
		build_check.set_pressed_no_signal(dbg.instant_build)
		mutation_check.set_pressed_no_signal(dbg.instant_mutation)
		passive_check.set_pressed_no_signal(dbg.passive.has(game.AI_PLAYER))
	set_speed(game.speed_mult)


func _heading(col: Control, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", Color("ffcf5a"))
	col.add_child(l)


func _row(col: Control) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 4)
	col.add_child(r)
	return r


func _btn(parent: Control, text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_press)
	parent.add_child(b)
	return b


func _check(parent: Control, text: String, on_toggle: Callable) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.focus_mode = Control.FOCUS_NONE
	c.toggled.connect(on_toggle)
	parent.add_child(c)
	return c
