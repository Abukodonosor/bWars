## Lobby (PLAY): a custom-game room in the menu's chitin and gold. Top: the
## slots in framed team blocks (lobby_team_blocks.gd) and the slot buttons.
## Bottom strip: map thumbnail (click a number to place the selected slot),
## info plate, game options (Speed, plus one "Advanced options" toggle that
## shows all the rest at once) and the lobby log.
## Bottom bar: Cancel, Select Map, Quick Match, team presets, START GAME.
##
## Menu contract (main_menu.gd loads this file by path): setup(choices),
## signals back_requested and settings_ready(MatchSettings). Edits go through
## a LobbyClient to a LocalHost (scripts/net/), the seam for LAN play.
extends Control

const Style = preload("res://scripts/ui/menu_style.gd")
const FactionsList = preload("res://scripts/factions_list.gd")
const MatchOptions = preload("res://scripts/ui/match_options.gd")
const MatchSettings = preload("res://scripts/ui/match_settings.gd")
const OptionsPanel = preload("res://scripts/ui/match_options_panel.gd")
const MatchSlots = preload("res://sim/match_slots.gd")
const SlotOps = preload("res://scripts/ui/lobby/slot_ops.gd")
const LT = preload("res://scripts/ui/lobby/lobby_theme.gd")
const TeamBlocks = preload("res://scripts/ui/lobby/lobby_team_blocks.gd")
const MapPanel = preload("res://scripts/ui/lobby/lobby_map_panel.gd")
const InfoPlate = preload("res://scripts/ui/lobby/lobby_info_plate.gd")
const OptionsBox = preload("res://scripts/ui/lobby/lobby_options_box.gd")
const LobbyLog = preload("res://scripts/ui/lobby/lobby_log.gd")
const Dialogs = preload("res://scripts/ui/lobby/lobby_dialogs.gd")
const LocalHost = preload("res://scripts/net/local_host.gd")
const LobbyClient = preload("res://scripts/net/lobby_client.gd")

signal settings_ready(settings: RefCounted)
signal back_requested

var choices: Dictionary = {}
## Flat playable races (FactionsList.races).
var races: Array = []
var slots: Array = []
var map_entry: Dictionary = {}
var selected := 0
var host := LocalHost.new()
var client := LobbyClient.new()
var blocks: TeamBlocks
var map_panel: MapPanel
var info: InfoPlate
var options_box: OptionsBox
var lobby_log: LobbyLog
var options: OptionsPanel
var start_button: Button
var start_reason: Label
var _dialog: Control


func setup(menu_choices: Dictionary) -> void:
	choices = menu_choices
	name = "Lobby"
	races = FactionsList.races(choices)
	client.connect_to(host)
	var col := Style.screen(self, 1400.0)
	theme = LT.theme()
	col.add_theme_constant_override("separation", 10)
	col.add_child(Style.title("Custom Game", 40))
	blocks = TeamBlocks.new()
	blocks.edited.connect(func(line: String) -> void: _op(line))
	blocks.picked.connect(func(i: int) -> void:
		selected = i
		_redraw())
	col.add_child(blocks)
	_slot_buttons(col)
	options = OptionsPanel.new()
	options.setup(MatchOptions.load_saved())
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 10)
	col.add_child(strip)
	map_panel = MapPanel.new()
	map_panel.start_clicked.connect(_place_selected)
	strip.add_child(map_panel)
	info = InfoPlate.new()
	LT.block(strip).add_child(info)
	options_box = OptionsBox.new()
	LT.block(strip).add_child(options_box)
	options_box.setup(options)
	options_box.handicap_all.connect(_handicap_all)
	lobby_log = LobbyLog.new()
	var log_block := LT.block(strip)
	(log_block.get_parent() as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_block.add_child(lobby_log)
	col.add_child(_bottom_bar())
	add_child(options)
	options.changed.connect(_refresh)
	var first: Dictionary = {}
	for m: Dictionary in choices.get("maps", []):
		if first.is_empty() or m["id"] == "twin_hollows":
			first = m
	_use_map(first, MatchSlots.defaults(int(first.get("players", 2))))
	lobby_log.add("Lobby opened. You are in slot 1.")
	var names := races.map(func(r: Dictionary) -> String: return str(r["label"]))
	lobby_log.add("Races: Random, " + ", ".join(PackedStringArray(names)))
	print("lobby: races = Random, %s" % ", ".join(PackedStringArray(names)))
	start_button.grab_focus.call_deferred()


func _small(t: String, f: Callable, tip := "") -> Button:
	var b := Style.button(t, f, false, tip)
	b.custom_minimum_size = Vector2(150, 38)
	b.add_theme_font_size_override("font_size", LT.FONT)
	return b


func _slot_buttons(parent: Control) -> void:
	var r := Style.button_row(parent)
	r.add_theme_constant_override("separation", 8)
	r.add_child(_small("Add Player", func() -> void: _op("Added a local player", SlotOps.add_player(slots, "human") >= 0),
		"Open the next free slot for a person (local seat; network later)"))
	r.add_child(_small("Add Computer", func() -> void: _op("Added a computer", SlotOps.add_player(slots, "bot") >= 0)))
	r.add_child(_small("Fill Computers", _fill))
	r.add_child(_small("Balance Teams", _balance, "Two even teams"))
	r.add_child(_small("Randomize", _randomize, "Random race and personality for every computer"))


func _fill() -> void:
	SlotOps.fill_bots(slots)
	_op("Filled open slots with computers")


func _balance() -> void:
	SlotOps.balance_teams(slots)
	_op("Teams balanced")


func _randomize() -> void:
	SlotOps.randomize_bots(slots, Time.get_ticks_usec())
	_op("Computers randomized")


func _bottom_bar() -> Control:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	bar.add_child(_small("Cancel", func() -> void: back_requested.emit()))
	bar.add_child(_small("Select Map", _open_map_dialog, "Pick another map (slots keep their settings)"))
	bar.add_child(_small("Quick Match", _open_quick_match, "Generate a balanced game against computers"))
	var presets := Style.options(["Team presets"] + SlotOps.PRESETS.keys())
	presets.custom_minimum_size = Vector2(170, 38)
	presets.item_selected.connect(func(k: int) -> void:
		if k > 0:
			var why := SlotOps.apply_preset(slots, presets.get_item_text(k))
			_op(why if not why.is_empty() else "Teams set to " + presets.get_item_text(k))
		presets.select(0))
	bar.add_child(presets)
	start_reason = Style.text("", false, LT.FONT)
	start_reason.add_theme_color_override("font_color", Color("ff8a6a"))
	start_reason.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	start_reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	start_reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Autowrap in an HBox: without a minimum width it collapses to one letter per line.
	start_reason.custom_minimum_size.x = 220
	bar.add_child(start_reason)
	start_button = Style.button("START GAME", start, true, "Start the match (Enter)")
	start_button.custom_minimum_size = Vector2(260, 58)
	bar.add_child(start_button)
	return bar


## Switches map, keeping slot settings where the slot still exists.
func _use_map(entry: Dictionary, new_slots: Array) -> void:
	map_entry = entry
	slots = SlotOps.fit_to_map(new_slots, int(entry.get("players", 2)))
	selected = mini(selected, slots.size() - 1)
	map_panel.show_map(entry)
	_redraw()


func _redraw() -> void:
	blocks.show_slots(slots, races, int(map_entry.get("players", 2)), selected)
	_refresh()


## After any slot edit: log it, redraw the blocks, recheck START.
func _op(line: String, ok := true) -> void:
	lobby_log.add(line if ok else "No free slot")
	_redraw.call_deferred()


func _handicap_all(pct: int) -> void:
	for s: Dictionary in slots:
		s["handicap_hp_pct"] = pct
	_op("Handicap %d%% for every slot" % pct)


func _place_selected(start: int) -> void:
	if not MatchSlots.is_active(slots[selected]):
		return
	for s: Dictionary in slots:
		if int(s.get("start_location", -1)) == start:
			s["start_location"] = MatchSlots.AUTO
	slots[selected]["start_location"] = start
	_op("Slot %d start %d" % [selected + 1, start + 1])


func _refresh() -> void:
	map_panel.show_slots(slots)
	info.show_info(map_entry, map_panel.header, slots)
	var why := reason()
	start_button.disabled = not why.is_empty()
	start_button.tooltip_text = why if not why.is_empty() else "Start the match (Enter)"
	start_reason.text = why
	client.send(settings())


## "" when the lobby can start, else why not.
func reason() -> String:
	if map_entry.is_empty():
		return "No maps found"
	return MatchSlots.validate(slots, int(map_entry.get("players", 2)))


func _open_map_dialog() -> void:
	_dialog = Dialogs.select_map(self, choices.get("maps", []), MatchSlots.active(slots).size(),
		str(map_entry.get("id", "")), func(m: Dictionary) -> void:
			_use_map(m, slots)
			lobby_log.add("Map: %s (%d slots)" % [m["label"], int(m["players"])], "Map"))


func _open_quick_match() -> void:
	_dialog = Dialogs.quick_match(self, choices.get("maps", []), Time.get_ticks_usec(), func(r: Dictionary) -> void:
		_use_map(r["map"], r["slots"])
		lobby_log.add("Quick Match on %s: review the slots, then START" % r["map"]["label"], "Map"))


## The settings START hands to the menu (MatchSettings with slots).
func settings() -> RefCounted:
	var s := MatchSettings.new()
	s.map_path = str(map_entry.get("path", ""))
	s.map_name = str(map_entry.get("label", ""))
	s.players = slots.duplicate(true)
	var act := MatchSlots.active(slots)
	var me: Array = act.filter(func(x: Dictionary) -> bool: return x["kind"] == "human")
	if not me.is_empty():
		s.you = str(me[0]["species"]) if not str(me[0]["species"]).is_empty() else str(me[0]["faction"])
	for x: Dictionary in act:
		if me.is_empty() or (x != me[0] and MatchSlots.team_key(x) != MatchSlots.team_key(me[0])):
			s.ai = str(x["species"]) if not str(x["species"]).is_empty() else str(x["faction"])
			s.difficulty = str(x.get("difficulty", "medium"))
			break
	s.spectate = me.is_empty()
	s.options = options.changed_values()
	return s


func start() -> void:
	if start_button.disabled:
		return
	var s := settings()
	MatchOptions.save(s.options)
	client.send(s)
	host.start()
	settings_ready.emit(s)


func _unhandled_input(event: InputEvent) -> void:
	if not visible or options.visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_ESCAPE:
		if is_instance_valid(_dialog):
			_dialog.queue_free()
		else:
			back_requested.emit()
		get_viewport().set_input_as_handled()
	elif (event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER) and not is_instance_valid(_dialog):
		start()
		get_viewport().set_input_as_handled()
