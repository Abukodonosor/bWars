## Start screen: first the game mode picker (ui/mode_select.gd, with Mods
## from ui/mods_screen.gd, and the Demo / Sandbox and Watch demo footer
## buttons, docs/DEMO.md), then Skirmish setup (map, side for each player,
## the bot's difficulty and personality from data/ai, sandbox, AI on/off) filtered by the mode, the map editor, and Quit. Start hands the choices to the match
## scene as launch flags (game.gd documents them), so a menu start and a
## command-line or editor "Play from here" start run the exact same code.
##
## Launched with match flags (godot --path client -- --map=...), it skips
## itself and starts the match straight away.
extends Control

const GAME_SCENE := "res://scenes/main.tscn"
const EDITOR_SCENE := "res://editor/editor_main.tscn"
const GameScript = preload("res://scripts/game.gd")
const Settings = preload("res://scripts/settings.gd")
const AiData = preload("res://sim/ai/ai_data.gd")
const FogSettings = preload("res://scripts/fog/fog_settings.gd")
const Mods = preload("res://sim/mods.gd")
const Rules = preload("res://sim/rules.gd")
const ModeSelect = preload("res://scripts/ui/mode_select.gd")
const ModsScreen = preload("res://scripts/ui/mods_screen.gd")

## Sides offered for each player: [label, --you/--ai value]. Species are
## read from data/factions/species so new ones show up without code.
var sides: Array = []
## [label, absolute path] per map in maps/*.json.
var maps: Array = []
## Modes of the active mods, and the sides / maps the picked mode allows.
var modes: Array = []
var shown_sides: Array = []
var shown_maps: Array = []
var mode_id := ""
var mode_overrides := {}
var mode_select: Control
var skirmish_root: Control
var mode_label: Label

var map_pick: OptionButton
var you_pick: OptionButton
var ai_pick: OptionButton
var difficulty_pick: OptionButton
var personality_pick: OptionButton
## Bot difficulty / personality ids in menu order.
var difficulty_ids: Array[String] = []
var personality_ids: Array[String] = []
var sandbox_check: CheckBox
var ai_check: CheckBox

var map_info: Label
var start_button: Button
var settings: RefCounted
var edge_check: CheckBox
var edge_speed_slider: HSlider
var edge_speed_label: Label
var confine_check: CheckBox
## Match setting "Fog of war": Normal / Explored only / Off (FogSettings.MODES).
var fog_pick: OptionButton
var fog_settings: RefCounted


func _ready() -> void:
	# A match confines the pointer to the window; menus never do.
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	settings = Settings.load_settings()
	var args := OS.get_cmdline_user_args()
	if Array(args).any(func(a: String) -> bool: return a.begins_with("--map") or a in ["--demo", "--arena", "--tour"]):
		GameScript.launch_args = args
		get_tree().change_scene_to_file.call_deferred(GAME_SCENE)
		return
	_load_choices()
	_build()


func _repo_dir(sub: String) -> String:
	return ProjectSettings.globalize_path("res://").path_join("..").path_join(sub).simplify_path()


## Maps, sides and modes come from the active mods (base = data/ and maps/).
func _load_choices() -> void:
	maps.clear()
	sides.clear()
	var active := Mods.load_active(ModsScreen.load_enabled())
	for e: String in active["errors"]:
		push_warning("mods: %s" % e)
	modes = active["modes"]
	var map_files: Array = active["maps"]
	if map_files.is_empty():
		var dir := _repo_dir("maps")
		if DirAccess.dir_exists_absolute(dir):
			for f in DirAccess.get_files_at(dir):
				map_files.append(dir.path_join(f))
	map_files.sort_custom(func(a: String, b: String) -> bool: return a.get_file() < b.get_file())
	for path: String in map_files:
		if path.get_extension() != "json":
			continue
		var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if j is Dictionary:
			maps.append({"label": str(j.get("name", path.get_file().get_basename())), "path": path,
				"id": str(j.get("id", path.get_file().get_basename())), "players": int(j.get("players", 2)),
				"info": "%s\n%d players, %dx%d" % [str(j.get("description", "")), int(j.get("players", 2)),
					int(j.get("width", 0)), int(j.get("height", 0))]})
	var faction_names := {}
	var species_defs: Array = []
	for e: Dictionary in active["merged"]["entries"]:
		if e["folder"] == "factions" and e["data"] is Dictionary:
			faction_names[str(e["id"])] = str(e["data"].get("name", e["id"]))
		elif e["folder"] == "species" and e["data"] is Dictionary:
			species_defs.append(e["data"])
	species_defs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a["id"]) < str(b["id"]))
	var factions_with_species := {}
	for j: Dictionary in species_defs:
		sides.append({"label": str(j.get("name", j["id"])), "value": str(j["id"]),
			"info": str(j.get("description", "")), "faction": str(j.get("faction", "")), "species": true})
		factions_with_species[str(j.get("faction", ""))] = true
	var ids := faction_names.keys()
	ids.sort()
	for id: String in ids:
		# Plain faction too, for factions without species and as a neutral pick.
		sides.append({"label": faction_names[id] + (" (base)" if factions_with_species.has(id) else ""),
			"value": id, "info": "", "faction": id, "species": false})


func _build() -> void:
	theme = load("res://scenes/ui/chitin_theme.tres")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color("17110b")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	skirmish_root = center
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	center.add_child(col)

	var title := Label.new()
	title.text = "BUG WARS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 60)
	title.add_theme_color_override("font_color", Color("ffcf5a"))
	title.add_theme_constant_override("outline_size", 10)
	title.add_theme_color_override("font_outline_color", Color.BLACK)
	col.add_child(title)
	var sub := Label.new()
	sub.text = "Every soldier was a worker once."
	sub.theme_type_variation = &"MutedLabel"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 16)
	col.add_child(sub)

	var panel := PanelContainer.new()
	panel.theme_type_variation = &"HudFrame"
	panel.custom_minimum_size = Vector2(560, 0)
	col.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	panel.add_child(margin)
	var form := VBoxContainer.new()
	form.add_theme_constant_override("separation", 8)
	margin.add_child(form)
	var heading := Label.new()
	heading.text = "Skirmish vs AI"
	heading.add_theme_font_size_override("font_size", 24)
	form.add_child(heading)
	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 12)
	form.add_child(mode_row)
	mode_label = Label.new()
	mode_label.name = "ModeLabel"
	mode_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mode_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mode_row.add_child(mode_label)
	var change := Button.new()
	change.focus_mode = Control.FOCUS_NONE
	change.name = "ChangeMode"
	change.text = "  Change mode  "
	change.pressed.connect(show_mode_select)
	mode_row.add_child(change)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 10)
	form.add_child(grid)
	map_pick = _row(grid, "Map")
	you_pick = _row(grid, "You")
	ai_pick = _row(grid, "AI opponent")
	_fill_pickers()
	var ai_data = AiData.load_dir()
	difficulty_pick = _row(grid, "AI difficulty")
	# First entry: the mode's own rules.ai_difficulty (no flag sent).
	difficulty_ids = [""] as Array[String]
	difficulty_pick.add_item("Mode default")
	for id in ai_data.difficulty_ids():
		difficulty_ids.append(id)
		difficulty_pick.add_item(str(ai_data.difficulty(id).get("name", id)))
		difficulty_pick.set_item_tooltip(difficulty_pick.item_count - 1, str(ai_data.difficulty(id).get("description", "")))
	difficulty_pick.select(0)
	personality_pick = _row(grid, "AI personality")
	personality_ids = ai_data.personality_ids()
	for id in personality_ids:
		personality_pick.add_item(str(ai_data.personality(id).get("name", id)))
		personality_pick.set_item_tooltip(personality_pick.item_count - 1, str(ai_data.personality(id).get("description", "")))
	personality_pick.select(maxi(0, personality_ids.find(AiData.DEFAULT_PERSONALITY)))
	map_info = Label.new()
	map_info.theme_type_variation = &"MutedLabel"
	map_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	map_info.custom_minimum_size = Vector2(520, 0)
	form.add_child(map_info)
	map_pick.item_selected.connect(func(_i: int) -> void: _update_info())
	you_pick.item_selected.connect(func(_i: int) -> void: _update_info())

	sandbox_check = CheckBox.new()
	sandbox_check.text = "Sandbox: both sides start with their mutation buildings"
	form.add_child(sandbox_check)
	ai_check = CheckBox.new()
	ai_check.text = "AI opponent plays (off = practice against a passive base)"
	ai_check.button_pressed = true
	form.add_child(ai_check)
	_build_fog_pick(form)

	_build_options(form)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	col.add_child(buttons)
	start_button = _button(buttons, "Start", start_match)
	start_button.disabled = maps.is_empty()
	start_button.custom_minimum_size = Vector2(180, 48)
	_button(buttons, "Map editor", func() -> void: get_tree().change_scene_to_file(EDITOR_SCENE))
	_button(buttons, "Quit", func() -> void: get_tree().quit())

	var help := Label.new()
	help.theme_type_variation = &"MutedLabel"
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	help.text = ("Left-click / drag: select    Right-click: move, gather, attack, enter building    Shift: queue\n" +
		"M move   S stop   H hold   A attack   G gather   B build   U mutate\n" +
		"Scroll: screen edge, arrow keys, middle-drag, minimap (letters are hotkeys, never camera)\n" +
		"Ctrl+1-9 set group, 1-9 recall    F1-F3 heroes    F7 fog of war on/off    F12 help and glossary    Shift+Esc: back to this menu")
	col.add_child(help)
	if maps.is_empty():
		map_info.text = "No maps found in %s" % _repo_dir("maps")
	else:
		_update_info()
	start_button.grab_focus.call_deferred()
	show_mode_select()


# --- Mode step (ui/mode_select.gd) ---

## The picker comes first; Next shows the skirmish form for that mode.
func show_mode_select() -> void:
	skirmish_root.visible = false
	if mode_select != null:
		mode_select.queue_free()
	mode_select = ModeSelect.new()
	mode_select.name = "ModeSelect"
	add_child(mode_select)
	mode_select.setup(modes)
	mode_select.chosen.connect(_on_mode_chosen)
	mode_select.mods_requested.connect(_show_mods)
	mode_select.add_footer_button("Demo / Sandbox", start_arena,
		"A small arena with every unit, hero and building on tap (Ctrl+Shift+D in game)")
	mode_select.add_footer_button("Watch demo", start_tour, "A guided, hands-off tour of the game (Esc skips)")
	mode_select.add_footer_button("Demo base", func() -> void:
		GameScript.launch_args = PackedStringArray(["--demo"])
		get_tree().change_scene_to_file(GAME_SCENE), "The built-in demo base, no map")
	mode_select.add_footer_button("Map editor", func() -> void: get_tree().change_scene_to_file(EDITOR_SCENE))
	mode_select.add_footer_button("Quit", func() -> void: get_tree().quit())


func _on_mode_chosen(id: String, custom: Dictionary) -> void:
	mode_id = id
	mode_overrides = custom
	mode_select.queue_free()
	mode_select = null
	_fill_pickers()
	var m := ModeSelect.find_mode(modes, id)
	var t := ModeSelect.card_text(m, custom)
	mode_label.text = "Mode: %s%s. Win: %s" % [t["title"], " (customized)" if t["customized"] else "",
		"; or ".join(t["win"])]
	sandbox_check.button_pressed = Rules.from_mode(m, custom).sandbox
	skirmish_root.visible = true
	_update_info()
	start_button.disabled = shown_maps.is_empty()
	start_button.grab_focus.call_deferred()


func _show_mods() -> void:
	var screen := ModsScreen.new()
	screen.name = "ModsScreen"
	add_child(screen)
	screen.setup()
	screen.closed.connect(func(changed: bool) -> void:
		if changed:
			_load_choices()
			show_mode_select())


## Fills the map and side pickers with what the current mode allows.
func _fill_pickers() -> void:
	var m := ModeSelect.find_mode(modes, mode_id)
	var rules = Rules.from_mode(m, mode_overrides) if not m.is_empty() else Rules.new()
	shown_maps = ModeSelect.filter_maps(maps, rules)
	shown_sides = ModeSelect.filter_sides(sides, rules)
	map_pick.clear()
	for mp in shown_maps:
		map_pick.add_item(mp["label"])
	you_pick.clear()
	ai_pick.clear()
	for sd in shown_sides:
		you_pick.add_item(sd["label"])
		ai_pick.add_item(sd["label"])
	you_pick.select(_side_index("red_ants", 0))
	ai_pick.select(_side_index("spiders", mini(1, shown_sides.size() - 1)))
	ai_pick.disabled = not rules.ai_enabled and not rules.waves_enabled


## Fog of war match setting, remembered in user://settings.cfg [fog].
## In the match, F7 or the minimap's eye toggles the map reveal (vs AI and
## sandbox).
func _build_fog_pick(form: VBoxContainer) -> void:
	fog_settings = FogSettings.load_fog()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	form.add_child(row)
	var l := Label.new()
	l.text = "Fog of war"
	row.add_child(l)
	fog_pick = OptionButton.new()
	fog_pick.name = "FogPick"
	for label in FogSettings.MODE_LABELS:
		fog_pick.add_item(label)
	fog_pick.selected = maxi(FogSettings.MODES.find(fog_settings.mode), 0)
	fog_pick.tooltip_text = ("Normal: black until explored, grey once seen.\n" +
		"Explored only: the whole map starts explored (no black), units still need sight.\n" +
		"Off: no fog.\nIn the match, %s or the eye on the minimap toggles it." % FogSettings.TOGGLE_KEY_NAME)
	fog_pick.item_selected.connect(func(i: int) -> void:
		fog_settings.mode = FogSettings.MODES[i]
		fog_settings.save())
	row.add_child(fog_pick)


## Camera options, saved to user://settings.cfg on every change.
func _build_options(form: VBoxContainer) -> void:
	var heading := Label.new()
	heading.text = "Options"
	heading.add_theme_font_size_override("font_size", 20)
	form.add_child(heading)
	edge_check = CheckBox.new()
	edge_check.name = "EdgeScroll"
	edge_check.text = "Edge scrolling: move the mouse to a screen edge to scroll"
	edge_check.button_pressed = settings.edge_scroll
	edge_check.toggled.connect(func(on: bool) -> void:
		settings.edge_scroll = on
		edge_speed_slider.editable = on
		_save_settings())
	form.add_child(edge_check)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	form.add_child(row)
	var l := Label.new()
	l.text = "Edge scroll speed"
	row.add_child(l)
	edge_speed_slider = HSlider.new()
	edge_speed_slider.name = "EdgeSpeed"
	edge_speed_slider.min_value = Settings.SPEED_MIN
	edge_speed_slider.max_value = Settings.SPEED_MAX
	edge_speed_slider.step = 0.05
	edge_speed_slider.value = settings.edge_speed
	edge_speed_slider.editable = settings.edge_scroll
	edge_speed_slider.custom_minimum_size = Vector2(260, 0)
	edge_speed_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(edge_speed_slider)
	edge_speed_label = Label.new()
	row.add_child(edge_speed_label)
	edge_speed_slider.value_changed.connect(func(v: float) -> void:
		settings.edge_speed = v
		_show_speed()
		_save_settings())
	_show_speed()
	confine_check = CheckBox.new()
	confine_check.name = "ConfineMouse"
	confine_check.text = "Keep the mouse inside the window during a match"
	confine_check.button_pressed = settings.confine_mouse
	confine_check.toggled.connect(func(on: bool) -> void:
		settings.confine_mouse = on
		_save_settings())
	form.add_child(confine_check)


func _show_speed() -> void:
	edge_speed_label.text = "%.2fx" % edge_speed_slider.value


func _save_settings() -> void:
	var err: Error = settings.save()
	if err != OK:
		push_warning("could not save settings to %s (error %d)" % [Settings.path, err])


func _row(grid: GridContainer, label: String) -> OptionButton:
	var l := Label.new()
	l.text = label
	grid.add_child(l)
	var o := OptionButton.new()
	o.name = label.replace(" ", "") + "Pick"
	o.custom_minimum_size = Vector2(320, 0)
	grid.add_child(o)
	return o


func _button(parent: Control, text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.name = text.replace(" ", "")
	b.text = "  %s  " % text
	b.custom_minimum_size = Vector2(140, 48)
	b.pressed.connect(on_press)
	parent.add_child(b)
	return b


func _side_index(value: String, fallback: int) -> int:
	for i in shown_sides.size():
		if shown_sides[i]["value"] == value:
			return i
	return fallback


func _update_info() -> void:
	var text: String = shown_maps[map_pick.selected]["info"] if map_pick.selected >= 0 else ""
	var side_info: String = shown_sides[you_pick.selected]["info"] if you_pick.selected >= 0 else ""
	map_info.text = text + ("\n\nYou: " + side_info if not side_info.is_empty() else "")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and skirmish_root.visible:
		if event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
			start_match()


## The flags a Start with the current choices passes to the match.
func match_args() -> PackedStringArray:
	var out := PackedStringArray(["--map=%s" % shown_maps[map_pick.selected]["path"],
		"--you=%s" % shown_sides[you_pick.selected]["value"], "--ai=%s" % shown_sides[ai_pick.selected]["value"]])
	var m := ModeSelect.find_mode(modes, mode_id)
	if not m.is_empty():
		out.append_array(ModeSelect.match_flags(m, mode_overrides))
	if difficulty_pick != null and difficulty_pick.selected > 0:
		out.append("--difficulty=%s" % difficulty_ids[difficulty_pick.selected])
	if personality_pick != null and personality_pick.selected >= 0:
		out.append("--personality=%s" % personality_ids[personality_pick.selected])
	if sandbox_check.button_pressed:
		out.append("--sandbox")
	if not ai_check.button_pressed:
		out.append("--no-ai")
	if fog_pick != null:
		out.append("--fog=%s" % FogSettings.MODES[maxi(fog_pick.selected, 0)])
	return out


## Demo / Sandbox flags: the demo arena, red ants vs spiders (the mode picker
## comes before the side pickers; other sides: --arena --you=... --ai=...).
func arena_args() -> PackedStringArray:
	return PackedStringArray(["--arena", "--you=red_ants", "--ai=spiders"])


func start_arena() -> void:
	GameScript.launch_args = arena_args()
	get_tree().change_scene_to_file(GAME_SCENE)


func start_tour() -> void:
	GameScript.launch_args = PackedStringArray(["--tour"])
	get_tree().change_scene_to_file(GAME_SCENE)


func start_match() -> void:
	if shown_maps.is_empty() or shown_sides.is_empty():
		return
	GameScript.launch_args = match_args()
	get_tree().change_scene_to_file(GAME_SCENE)
