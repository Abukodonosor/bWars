## One slot row: number, colour (click cycles to the next free colour),
## name/kind dropdown (the player, "Computer (Normal)", Open, Closed), team,
## race, species, handicap, and a cog for start location, personality and
## name (lobby_row_menu.gd). Click the row to select it (blue). Edits the
## slot dict in place and emits edited(log line).
extends PanelContainer

const MatchSlots = preload("res://sim/match_slots.gd")
const Palette = preload("res://scripts/ui/lobby/lobby_palette.gd")
const SlotOps = preload("res://scripts/ui/lobby/slot_ops.gd")
const LT = preload("res://scripts/ui/lobby/lobby_theme.gd")
const RowMenu = preload("res://scripts/ui/lobby/lobby_row_menu.gd")

signal edited(log_line: String)
signal picked(index: int)

## Kind entries after the player entry: [label, kind, difficulty].
const KINDS := [["Computer (Easy)", "bot", "easy"], ["Computer (Normal)", "bot", "medium"],
	["Computer (Hard)", "bot", "hard"], ["Computer (Brutal)", "bot", "brutal"], ["Open", "open", ""], ["Closed", "closed", ""]]
const HANDICAPS: Array[int] = [100, 90, 80, 70, 60, 50]

var slots: Array = []
var index := 0
## [{id, name, description, color}] and faction id -> same for species.
var factions: Array = []
var species: Dictionary = {}
var start_count := 2
var _syncing := false


func setup(all_slots: Array, i: int, faction_list: Array, species_by: Dictionary, starts: int, selected: bool) -> void:
	slots = all_slots
	index = i
	factions = faction_list
	species = species_by
	start_count = starts
	var s: Dictionary = slots[i]
	var active := MatchSlots.is_active(s)
	custom_minimum_size.y = LT.ROW_H
	add_theme_stylebox_override("panel", LT.row_style(selected, s["kind"] == "human", active))
	gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			picked.emit(index))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	add_child(row)
	_syncing = true
	var num := LT.caps(str(s["slot"]), Color("c9b48a"), LT.FONT)
	num.custom_minimum_size.x = 20
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(num)
	var c := Palette.color(int(s.get("colour", 0)))
	var colour := Button.new()
	colour.custom_minimum_size = Vector2(28, 26)
	colour.tooltip_text = "%s (click for the next free colour)" % Palette.name_of(int(s.get("colour", 0)))
	colour.add_theme_stylebox_override("normal", LT.box(c, Color.BLACK, 2, 0, 3))
	colour.add_theme_stylebox_override("hover", LT.box(c.lightened(0.2), Color.WHITE, 2, 0, 3))
	colour.add_theme_stylebox_override("disabled", LT.box(c.darkened(0.6), Color.BLACK, 2, 0, 3))
	colour.disabled = not active
	colour.pressed.connect(_next_colour)
	row.add_child(colour)
	var who := _pick(row, 196, "Who plays this slot")
	who.add_item(_player_label(s))
	for k: Array in KINDS:
		who.add_item(k[0])
	who.select(_kind_index(s))
	who.item_selected.connect(_on_kind)
	var team := _pick(row, 62, "Team (- = on their own)")
	team.add_item("-")
	for t in MatchSlots.MAX_TEAMS:
		team.add_item(str(t + 1))
	team.select(clampi(int(s.get("team", 0)), 0, MatchSlots.MAX_TEAMS))
	team.item_selected.connect(func(t: int) -> void: _put("team", t, "team " + ("none" if t == 0 else str(t))))
	var race := _pick(row, 150, "Race")
	race.add_item("Random")
	for f: Dictionary in factions:
		race.add_item(str(f["name"]))
		race.set_item_tooltip(race.item_count - 1, "%s: %s" % [f["name"], f["description"]])
	race.select(factions.map(func(f: Dictionary) -> String: return f["id"]).find(s.get("faction")) + 1)
	race.item_selected.connect(_on_race)
	var list: Array = species.get(s.get("faction"), [])
	var sp := _pick(row, 124, "Species of the race")
	sp.add_item("Random" if not list.is_empty() else "-")
	for x: Dictionary in list:
		sp.add_item(str(x["name"]))
		sp.set_item_tooltip(sp.item_count - 1, str(x["description"]))
	sp.select(list.map(func(x: Dictionary) -> String: return x["id"]).find(s.get("species")) + 1)
	sp.item_selected.connect(func(k: int) -> void:
		_put("species", MatchSlots.RANDOM if k == 0 else str(list[k - 1]["id"]), "species " + sp.get_item_text(k)))
	var hc := _pick(row, 74, "Handicap: max HP of every unit and building")
	for h in HANDICAPS:
		hc.add_item("%d%%" % h)
	hc.select(maxi(0, HANDICAPS.find(int(s.get("handicap_hp_pct", 100)))))
	hc.item_selected.connect(func(k: int) -> void: _put("handicap_hp_pct", HANDICAPS[k], "handicap %d%%" % HANDICAPS[k]))
	for ctl: Control in [team, race, hc]:
		ctl.disabled = not active
	sp.disabled = not active or list.is_empty()
	var cog := Button.new()
	cog.text = "..."
	cog.custom_minimum_size = Vector2(32, 26)
	cog.tooltip_text = "Start location, personality, name"
	cog.disabled = not active
	cog.pressed.connect(func() -> void:
		RowMenu.open(cog, slots[index], start_count, func(line: String) -> void: edited.emit("Slot %d %s" % [index + 1, line])))
	row.add_child(cog)
	_syncing = false


func _pick(row: HBoxContainer, w: float, tip: String) -> OptionButton:
	var o := OptionButton.new()
	o.custom_minimum_size = Vector2(w, 28)
	o.fit_to_longest_item = false
	o.clip_text = true
	o.tooltip_text = tip
	row.add_child(o)
	return o


static func _player_label(s: Dictionary) -> String:
	if s["kind"] != "human":
		return "Player"
	return str(s["name"]) + ("" if int(s["slot"]) == 1 else " (local)")


static func _kind_index(s: Dictionary) -> int:
	if s["kind"] == "human":
		return 0
	for i in KINDS.size():
		if KINDS[i][1] == s["kind"] and (s["kind"] != "bot" or KINDS[i][2] == str(s.get("difficulty", "medium"))):
			return i + 1
	return 2 if s["kind"] == "bot" else KINDS.size()


func _on_kind(k: int) -> void:
	if _syncing:
		return
	var kind: String = "human" if k == 0 else KINDS[k - 1][1]
	SlotOps.set_kind(slots, index, kind, "" if k == 0 else KINDS[k - 1][2])
	edited.emit("Slot %d set to %s" % [index + 1, "Player" if k == 0 else KINDS[k - 1][0]])


func _on_race(k: int) -> void:
	var s: Dictionary = slots[index]
	s["species"] = MatchSlots.RANDOM
	if k == 0:
		_put("faction", MatchSlots.RANDOM, "race Random")
		return
	if (species.get(factions[k - 1]["id"], []) as Array).is_empty():
		s["species"] = ""
	_put("faction", str(factions[k - 1]["id"]), "race " + str(factions[k - 1]["name"]))


func _next_colour() -> void:
	var s: Dictionary = slots[index]
	var used := {}
	for o: Dictionary in slots:
		if o != s and MatchSlots.is_active(o):
			used[int(o.get("colour", 0))] = true
	var c := int(s.get("colour", 0))
	for step in Palette.COLORS.size():
		c = (c + 1) % Palette.COLORS.size()
		if not used.has(c):
			break
	_put("colour", c, "colour " + Palette.name_of(c))


func _put(key: String, v: Variant, what: String) -> void:
	if _syncing:
		return
	slots[index][key] = v
	edited.emit("Slot %d %s" % [index + 1, what])
