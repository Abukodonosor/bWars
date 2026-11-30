## Demo / Sandbox control panel (Ctrl+Shift+D or the Sandbox button).
##
## Every world-changing action is a Command.debug_* (or an ordinary Command)
## issued to the sim, which only applies them in a sandbox World; the panel
## never writes to entities. Client-only switches (game speed multiplier,
## pause/step, the enemy AI, collision shapes) live on the game node. Each
## button calls a public method so headless tests can drive the panel
## without real input. docs/DEMO.md lists what each control does.
extends "res://scripts/ui/sandbox_panel/panel_actions.gd"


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
