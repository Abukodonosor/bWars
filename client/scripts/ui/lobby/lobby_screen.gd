## Lobby (PLAY): a custom-game room in the menu theme. Left: map preview with
## numbered start locations and map info. Centre: one row per start location
## (lobby_slot_row.gd) and the slot buttons. Right: Game Options and the
## lobby log. Bottom: Cancel, Select Map, Quick Match, team presets, START.
##
## Menu contract (main_menu.gd loads this file by path): setup(choices),
## signals back_requested and settings_ready(MatchSettings). Edits go through
## a LobbyClient to a LocalHost (scripts/net/), the seam for LAN play.
extends Control

const Style = preload("res://scripts/ui/menu_style.gd")
const Choices = preload("res://scripts/ui/menu_choices.gd")
const MatchOptions = preload("res://scripts/ui/match_options.gd")
const MatchSettings = preload("res://scripts/ui/match_settings.gd")
const OptionsPanel = preload("res://scripts/ui/match_options_panel.gd")
const MatchSlots = preload("res://sim/match_slots.gd")
const SlotOps = preload("res://scripts/ui/lobby/slot_ops.gd")
const SlotRow = preload("res://scripts/ui/lobby/lobby_slot_row.gd")
const MapPanel = preload("res://scripts/ui/lobby/lobby_map_panel.gd")
const SidePanel = preload("res://scripts/ui/lobby/lobby_side_panel.gd")
const Dialogs = preload("res://scripts/ui/lobby/lobby_dialogs.gd")
const LocalHost = preload("res://scripts/net/local_host.gd")
const LobbyClient = preload("res://scripts/net/lobby_client.gd")

signal settings_ready(settings: RefCounted)
signal back_requested

var choices: Dictionary = {}
var races: Array = []
var slots: Array = []
var map_entry: Dictionary = {}
var host := LocalHost.new()
var client := LobbyClient.new()
var map_panel: MapPanel
var side: SidePanel
var options: OptionsPanel
var rows: VBoxContainer
var start_button: Button
var start_reason: Label
var _dialog: Control


func setup(menu_choices: Dictionary) -> void:
	choices = menu_choices
	name = "Lobby"
	races = Choices.sides(choices)
	host.modes = choices.get("modes", [])
	client.connect_to(host)
	var col := Style.screen(self, 1232.0)
	col.add_child(Style.title("Custom Game", 40))
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 12)
	col.add_child(cols)
	map_panel = MapPanel.new()
	Style.panel(cols).add_child(map_panel)
	var centre := Style.panel(cols)
	centre.add_child(Style.heading("Players"))
	rows = VBoxContainer.new()
	rows.add_theme_constant_override("separation", 3)
	centre.add_child(rows)
	_slot_buttons(centre)
	options = OptionsPanel.new()
	options.setup(choices.get("modes", []), MatchOptions.PRIMARY, MatchOptions.load_saved()["values"])
	side = SidePanel.new()
	Style.panel(cols).add_child(side)
	side.setup(options)
	col.add_child(_bottom_bar())
	add_child(options)
	options.changed.connect(_refresh)
	var maps: Array = choices.get("maps", [])
	var first: Dictionary = {}
	for m: Dictionary in maps:
		if first.is_empty() or m["id"] == "twin_hollows":
			first = m
	_use_map(first, MatchSlots.defaults(int(first.get("players", 2))))
	side.log_line("Lobby opened. You are in slot 1.")
	start_button.grab_focus.call_deferred()


func _small(t: String, f: Callable, tip := "") -> Button:
	var b := Style.button(t, f, false, tip)
	b.custom_minimum_size = Vector2(112, 34)
	b.add_theme_font_size_override("font_size", 14)
	return b


func _slot_buttons(parent: Control) -> void:
	var r := Style.button_row(parent)
	r.add_theme_constant_override("separation", 6)
	r.add_child(_small("Add Player", func() -> void: _op("Added a local player", SlotOps.add_player(slots, "human") >= 0),
		"Open the next free slot for a human (local seat; network later)"))
	r.add_child(_small("Add Bot", func() -> void: _op("Added a computer", SlotOps.add_player(slots, "bot") >= 0)))
	r.add_child(_small("Fill Bots", _fill))
	r.add_child(_small("Balance", _balance, "Two even teams"))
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
	var presets := Style.options(["Teams..."] + SlotOps.PRESETS.keys())
	presets.tooltip_text = "Team shortcuts"
	presets.item_selected.connect(func(k: int) -> void:
		if k > 0:
			var why := SlotOps.apply_preset(slots, presets.get_item_text(k))
			_op(why if not why.is_empty() else "Teams set to " + presets.get_item_text(k))
		presets.select(0))
	bar.add_child(presets)
	start_reason = Style.text("", false, 15)
	start_reason.add_theme_color_override("font_color", Color("ff8a6a"))
	start_reason.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	start_reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	start_reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bar.add_child(start_reason)
	start_button = Style.button("START GAME", start, true, "Start the match (Enter)")
	start_button.custom_minimum_size = Vector2(240, 56)
	bar.add_child(start_button)
	return bar


## Switches map, keeping slot settings where the slot still exists.
func _use_map(entry: Dictionary, new_slots: Array) -> void:
	map_entry = entry
	slots = SlotOps.fit_to_map(new_slots, int(entry.get("players", 2)))
	map_panel.show_map(entry)
	_rebuild_rows()
	_refresh()


func _rebuild_rows() -> void:
	for c in rows.get_children():
		c.queue_free()
	for i in slots.size():
		var r := SlotRow.new()
		r.setup(slots, i, races, int(map_entry.get("players", 2)))
		r.edited.connect(func(line: String) -> void: _op(line))
		rows.add_child(r)


## After any slot edit: log it, redraw rows, recheck START.
func _op(line: String, ok := true) -> void:
	if ok and not line.is_empty():
		side.log_line(line)
	elif not ok:
		side.log_line("No free slot")
	_rebuild_rows.call_deferred()
	_refresh()


func _refresh() -> void:
	map_panel.show_slots(slots)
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
			side.log_line("Map: %s (%d slots)" % [m["label"], int(m["players"])]))


func _open_quick_match() -> void:
	_dialog = Dialogs.quick_match(self, choices.get("maps", []), Time.get_ticks_usec(), func(r: Dictionary) -> void:
		_use_map(r["map"], r["slots"])
		side.log_line("Quick Match on %s: review the slots, then START" % r["map"]["label"]))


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
	s.mode_id = options.mode_id()
	s.options = options.changed_values()
	return s


func start() -> void:
	if start_button.disabled:
		return
	var s := settings()
	MatchOptions.save(s.mode_id, s.options)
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
