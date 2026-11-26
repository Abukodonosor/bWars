## Match setup (PLAY or a custom game): a centred two-column panel. Left:
## map, your faction and species, and the opponent (bot, practice or two
## bots to watch; enemy faction or Random, species, difficulty,
## personality). Right: the Options panel (match_options_panel.gd). START
## stays visible at the bottom (the columns scroll); Back or Esc returns.
extends Control

const Style = preload("res://scripts/ui/menu_style.gd")
const Choices = preload("res://scripts/ui/menu_choices.gd")
const MatchOptions = preload("res://scripts/ui/match_options.gd")
const OptionsPanel = preload("res://scripts/ui/match_options_panel.gd")
const AiData = preload("res://sim/ai/ai_data.gd")
const Rules = preload("res://sim/rules.gd")
const FogSettings = preload("res://scripts/fog/fog_settings.gd")

signal start_requested(args: PackedStringArray)
signal back_requested

const OPPONENTS: Array[String] = ["bot", "none", "two_bots"]
const OPPONENT_LABELS: Array[String] = ["Bot", "No opponent (practice)", "Two bots (watch)"]
const RANDOM := "random"

var choices: Dictionary = {}
var shown_maps: Array = []
var map_pick: OptionButton
var faction_pick: OptionButton
var species_pick: OptionButton
var opponent_pick: OptionButton
var enemy_pick: OptionButton
var enemy_species_pick: OptionButton
var difficulty_pick: OptionButton
var personality_pick: OptionButton
var map_info: Label
var options: OptionsPanel
var start_button: Button
var _difficulties: Array[String] = []
var _personalities: Array[String] = []
var _species := {}
var rng := RandomNumberGenerator.new()


func setup(menu_choices: Dictionary, mode_id: String = MatchOptions.PRIMARY) -> void:
	choices = menu_choices
	name = "MatchSetup"
	theme = load(Style.THEME)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Style.BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		col.set("offset_" + side, 20.0 if side in ["left", "top"] else -20.0)
	col.add_theme_constant_override("separation", 12)
	add_child(col)
	col.add_child(Style.title("Match setup", 44))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 18)
	center.add_child(cols)
	_build_left(Style.panel(cols, 470.0))
	var right := Style.panel(cols, 470.0)
	options = OptionsPanel.new()
	right.add_child(options)
	var saved := MatchOptions.load_saved()
	var initial: Dictionary = saved["values"] if saved["mode"] == mode_id else {}
	if not initial.has("fog") and mode_id == MatchOptions.PRIMARY:
		initial["fog"] = FogSettings.load_fog().mode
	options.setup(choices["modes"], mode_id, initial)
	options.changed.connect(_refilter)
	var buttons := Style.button_row(col)
	buttons.add_child(Style.button("Back", func() -> void: back_requested.emit()))
	start_button = Style.button("START", start, true)
	start_button.name = "Start"
	buttons.add_child(start_button)
	_refilter()
	start_button.grab_focus.call_deferred()


func _build_left(box: VBoxContainer) -> void:
	box.add_child(Style.text("Map and side", false, Style.HEADING_SIZE))
	var g := Style.grid()
	box.add_child(g)
	map_pick = Style.row(g, "Map", OptionButton.new()) as OptionButton
	map_pick.item_selected.connect(func(_i: int) -> void: _update_info())
	var factions: Array = choices["factions"]
	faction_pick = Style.row(g, "Faction", Style.options(factions.map(func(f: Dictionary) -> String: return f["name"]))) as OptionButton
	species_pick = Style.row(g, "Species", OptionButton.new()) as OptionButton
	faction_pick.item_selected.connect(func(_i: int) -> void: _fill_species(species_pick, _faction(faction_pick)))
	species_pick.item_selected.connect(func(_i: int) -> void: _update_info())
	map_info = Style.text("", true, 16)
	map_info.custom_minimum_size = Vector2(430, 0)
	box.add_child(map_info)
	box.add_child(Style.text("Opponent", false, Style.HEADING_SIZE))
	var o := Style.grid()
	box.add_child(o)
	opponent_pick = Style.row(o, "Opponent", Style.options(OPPONENTS, OPPONENT_LABELS)) as OptionButton
	opponent_pick.item_selected.connect(func(_i: int) -> void: _enable_enemy())
	var enemy_labels: Array = ["Random"] + factions.map(func(f: Dictionary) -> String: return f["name"])
	enemy_pick = Style.row(o, "Enemy faction", Style.options(enemy_labels)) as OptionButton
	enemy_species_pick = Style.row(o, "Enemy species", OptionButton.new()) as OptionButton
	enemy_pick.item_selected.connect(func(_i: int) -> void:
		_fill_species(enemy_species_pick, _enemy_faction())
		_enable_enemy())
	var ai = AiData.load_dir()
	_difficulties = ai.difficulty_ids()
	difficulty_pick = Style.row(o, "Difficulty", Style.options(_difficulties,
		_difficulties.map(func(id: String) -> String: return str(ai.difficulty(id).get("name", id))))) as OptionButton
	difficulty_pick.select(maxi(0, _difficulties.find(AiData.DEFAULT_DIFFICULTY)))
	_personalities = ai.personality_ids()
	personality_pick = Style.row(o, "Personality", Style.options(_personalities,
		_personalities.map(func(id: String) -> String: return str(ai.personality(id).get("name", id))))) as OptionButton
	personality_pick.select(maxi(0, _personalities.find(AiData.DEFAULT_PERSONALITY)))
	var fi := factions.map(func(f: Dictionary) -> String: return f["id"]).find("ants")
	faction_pick.select(maxi(fi, 0))
	_fill_species(species_pick, _faction(faction_pick), "red_ants")
	_fill_species(enemy_species_pick, "")
	_enable_enemy()


func _faction(pick: OptionButton) -> String:
	var f: Array = choices["factions"]
	return str(f[pick.selected]["id"]) if pick.selected >= 0 and pick.selected < f.size() else ""


func _enemy_faction() -> String:
	return "" if enemy_pick.selected <= 0 else str(choices["factions"][enemy_pick.selected - 1]["id"])


func _fill_species(pick: OptionButton, faction_id: String, prefer: String = "") -> void:
	var list: Array = Choices.species_of(choices["species"], faction_id)
	_species[pick] = [""] + list.map(func(s: Dictionary) -> String: return s["id"])
	pick.clear()
	pick.add_item("Base faction" if not faction_id.is_empty() else "Any")
	for s: Dictionary in list:
		pick.add_item(s["name"])
	pick.select(maxi(0, (_species[pick] as Array).find(prefer)))
	_update_info()


func _enable_enemy() -> void:
	var bot := opponent_pick.selected != 1
	enemy_pick.disabled = false
	enemy_species_pick.disabled = enemy_pick.selected <= 0
	difficulty_pick.disabled = not bot
	personality_pick.disabled = not bot


## Maps the current rules allow.
func _refilter() -> void:
	var rules = Rules.from_mode(options.mode, options.overrides())
	shown_maps = MatchOptions.filter_maps(choices["maps"], rules)
	var keep := map_pick.get_item_text(map_pick.selected) if map_pick.selected >= 0 else ""
	map_pick.clear()
	for m: Dictionary in shown_maps:
		map_pick.add_item(m["label"])
		if m["label"] == keep:
			map_pick.select(map_pick.item_count - 1)
	start_button.disabled = shown_maps.is_empty() or (choices["factions"] as Array).is_empty()
	_update_info()


func _update_info() -> void:
	if map_info == null:
		return
	var t: String = shown_maps[map_pick.selected]["info"] if map_pick.selected >= 0 and not shown_maps.is_empty() \
		else "No map fits these options."
	map_info.text = t


func _picked_species(pick: OptionButton) -> String:
	var ids: Array = _species.get(pick, [""])
	return str(ids[pick.selected]) if pick.selected >= 0 and pick.selected < ids.size() else ""


## The flags START passes to the match (game.gd documents them).
func match_args() -> PackedStringArray:
	var enemy := _enemy_faction()
	if enemy.is_empty():
		enemy = Choices.random_faction(choices["factions"], rng)
	var out := PackedStringArray([
		"--map=%s" % (shown_maps[map_pick.selected]["path"] if map_pick.selected >= 0 else ""),
		"--you=%s" % Choices.side_value(_faction(faction_pick), _picked_species(species_pick)),
		"--ai=%s" % Choices.side_value(enemy, _picked_species(enemy_species_pick) if enemy_pick.selected > 0 else ""),
		"--difficulty=%s" % _difficulties[maxi(0, difficulty_pick.selected)],
		"--personality=%s" % _personalities[maxi(0, personality_pick.selected)]])
	out.append_array(options.flags())
	match OPPONENTS[maxi(0, opponent_pick.selected)]:
		"none":
			out.append("--no-ai")
		"two_bots":
			out.append("--spectate")
	return out


func start() -> void:
	if start_button.disabled:
		return
	MatchOptions.save(options.mode_id(), options.changed_values())
	start_requested.emit(match_args())


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_ESCAPE:
		back_requested.emit()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
		start()
		get_viewport().set_input_as_handled()
