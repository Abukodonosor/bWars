## Start screen: Skirmish vs AI setup (map, side for each player, the bot's
## difficulty and personality from data/ai, sandbox, AI on/off), the map
## editor, and Quit. Start hands the choices to the match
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

## Sides offered for each player: [label, --you/--ai value]. Species are
## read from data/factions/species so new ones show up without code.
var sides: Array = []
## [label, absolute path] per map in maps/*.json.
var maps: Array = []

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


func _ready() -> void:
	# A match confines the pointer to the window; menus never do.
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	settings = Settings.load_settings()
	var args := OS.get_cmdline_user_args()
	if Array(args).any(func(a: String) -> bool: return a.begins_with("--map") or a == "--demo"):
		GameScript.launch_args = args
		get_tree().change_scene_to_file.call_deferred(GAME_SCENE)
		return
	_load_choices()
	_build()


func _repo_dir(sub: String) -> String:
	return ProjectSettings.globalize_path("res://").path_join("..").path_join(sub).simplify_path()


func _load_choices() -> void:
	var dir := _repo_dir("maps")
	var files := DirAccess.get_files_at(dir) if DirAccess.dir_exists_absolute(dir) else PackedStringArray()
	files.sort()
	for f in files:
		if f.get_extension() != "json":
			continue
		var path := dir.path_join(f)
		var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if j is Dictionary:
			maps.append({"label": str(j.get("name", f.get_basename())), "path": path,
				"info": "%s\n%d players, %dx%d" % [str(j.get("description", "")), int(j.get("players", 2)),
					int(j.get("width", 0)), int(j.get("height", 0))]})
	var factions_dir := _repo_dir("data/factions")
	var faction_names := {}
	for f in DirAccess.get_files_at(factions_dir):
		var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(factions_dir.path_join(f)))
		if j is Dictionary and j.has("id"):
			faction_names[str(j["id"])] = str(j.get("name", j["id"]))
	var species_dir := factions_dir.path_join("species")
	var species_files := DirAccess.get_files_at(species_dir) if DirAccess.dir_exists_absolute(species_dir) \
		else PackedStringArray()
	species_files.sort()
	var factions_with_species := {}
	for f in species_files:
		var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(species_dir.path_join(f)))
		if j is Dictionary and j.has("id"):
			sides.append({"label": str(j.get("name", j["id"])), "value": str(j["id"]),
				"info": str(j.get("description", ""))})
			factions_with_species[str(j.get("faction", ""))] = true
	var ids := faction_names.keys()
	ids.sort()
	for id: String in ids:
		# Plain faction too, for factions without species and as a neutral pick.
		sides.append({"label": faction_names[id] + (" (base)" if factions_with_species.has(id) else ""),
			"value": id, "info": ""})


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

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 10)
	form.add_child(grid)
	map_pick = _row(grid, "Map")
	for m in maps:
		map_pick.add_item(m["label"])
	you_pick = _row(grid, "You")
	ai_pick = _row(grid, "AI opponent")
	for s in sides:
		you_pick.add_item(s["label"])
		ai_pick.add_item(s["label"])
	you_pick.select(_side_index("red_ants", 0))
	ai_pick.select(_side_index("spiders", mini(1, sides.size() - 1)))
	var ai_data = AiData.load_dir()
	difficulty_pick = _row(grid, "AI difficulty")
	difficulty_ids = ai_data.difficulty_ids()
	for id in difficulty_ids:
		difficulty_pick.add_item(str(ai_data.difficulty(id).get("name", id)))
		difficulty_pick.set_item_tooltip(difficulty_pick.item_count - 1, str(ai_data.difficulty(id).get("description", "")))
	difficulty_pick.select(maxi(0, difficulty_ids.find(AiData.DEFAULT_DIFFICULTY)))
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
		"Ctrl+1-9 set group, 1-9 recall    F1-F3 heroes    F12 help and glossary    Shift+Esc: back to this menu")
	col.add_child(help)
	if maps.is_empty():
		map_info.text = "No maps found in %s" % _repo_dir("maps")
	else:
		_update_info()
	start_button.grab_focus.call_deferred()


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
	b.name = text.replace(" ", "")
	b.text = "  %s  " % text
	b.custom_minimum_size = Vector2(140, 48)
	b.pressed.connect(on_press)
	parent.add_child(b)
	return b


func _side_index(value: String, fallback: int) -> int:
	for i in sides.size():
		if sides[i]["value"] == value:
			return i
	return fallback


func _update_info() -> void:
	var text: String = maps[map_pick.selected]["info"] if map_pick.selected >= 0 else ""
	var side_info: String = sides[you_pick.selected]["info"] if you_pick.selected >= 0 else ""
	map_info.text = text + ("\n\nYou: " + side_info if not side_info.is_empty() else "")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
			start_match()


## The flags a Start with the current choices passes to the match.
func match_args() -> PackedStringArray:
	var out := PackedStringArray(["--map=%s" % maps[map_pick.selected]["path"],
		"--you=%s" % sides[you_pick.selected]["value"], "--ai=%s" % sides[ai_pick.selected]["value"]])
	if difficulty_pick != null and difficulty_pick.selected >= 0:
		out.append("--difficulty=%s" % difficulty_ids[difficulty_pick.selected])
	if personality_pick != null and personality_pick.selected >= 0:
		out.append("--personality=%s" % personality_ids[personality_pick.selected])
	if sandbox_check.button_pressed:
		out.append("--sandbox")
	if not ai_check.button_pressed:
		out.append("--no-ai")
	return out


func start_match() -> void:
	if maps.is_empty():
		return
	GameScript.launch_args = match_args()
	get_tree().change_scene_to_file(GAME_SCENE)
