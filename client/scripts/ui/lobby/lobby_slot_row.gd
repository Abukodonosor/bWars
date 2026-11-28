## One player slot row of the lobby: colour, name, status (Human / Computer
## with difficulty / Open / Closed), team, race, handicap, start location and
## a close button. Edits the slot dict in place and emits edited(what) with a
## log line ("Slot 2 set to Computer (Normal)"). The human row is framed.
extends PanelContainer

const MatchSlots = preload("res://sim/match_slots.gd")
const Palette = preload("res://scripts/ui/lobby/lobby_palette.gd")
const SlotOps = preload("res://scripts/ui/lobby/slot_ops.gd")

signal edited(log_line: String)

## Status entries: [label, kind, difficulty].
const STATUS := [["Human", "human", ""], ["Computer (Easy)", "bot", "easy"], ["Computer (Normal)", "bot", "medium"],
	["Computer (Hard)", "bot", "hard"], ["Computer (Brutal)", "bot", "brutal"], ["Open", "open", ""], ["Closed", "closed", ""]]
const HANDICAPS: Array[int] = [100, 90, 80, 70, 60, 50]
const FONT := 14

var slots: Array = []
var index := 0
## Race entries: [{value, faction, species, name, description, color}].
var races: Array = []
var start_count := 2
var _syncing := false


func setup(all_slots: Array, i: int, race_list: Array, starts: int) -> void:
	slots = all_slots
	index = i
	races = race_list
	start_count = starts
	var s: Dictionary = slots[i]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	add_child(row)
	_syncing = true
	var colour := _pick(row, 52, "Player colour")
	for c in Palette.COLORS.size():
		colour.add_icon_item(_swatch(Palette.color(c)), "")
		colour.set_item_tooltip(c, Palette.name_of(c))
	colour.select(int(s.get("colour", 0)) % Palette.COLORS.size())
	colour.item_selected.connect(func(c: int) -> void: _put("colour", c, "colour %s" % Palette.name_of(c)))
	var name_label := Label.new()
	name_label.custom_minimum_size.x = 84
	name_label.clip_text = true
	name_label.add_theme_font_size_override("font_size", FONT)
	name_label.text = _name(s)
	row.add_child(name_label)
	var status := _pick(row, 150, "Who plays this slot")
	for e: Array in STATUS:
		status.add_item(e[0])
	status.select(_status_index(s))
	status.item_selected.connect(_on_status)
	var active := MatchSlots.is_active(s)
	var team := _pick(row, 76, "Team (none = everyone for themselves)")
	team.add_item("None")
	for t in MatchSlots.MAX_TEAMS:
		team.add_item("Team %d" % (t + 1))
	team.select(clampi(int(s.get("team", 0)), 0, MatchSlots.MAX_TEAMS))
	team.item_selected.connect(func(t: int) -> void: _put("team", t, "team " + ("none" if t == 0 else str(t))))
	var race := _pick(row, 120, "Race")
	race.add_item("Random")
	race.set_item_tooltip(0, "A random race and species when the match starts")
	for r: Dictionary in races:
		race.add_icon_item(_swatch(Color.html(str(r["color"])) if Color.html_is_valid(str(r["color"])) else Color.GRAY), str(r["name"]))
		race.set_item_tooltip(race.item_count - 1, str(r["description"]))
	race.select(_race_index(s))
	race.item_selected.connect(_on_race)
	var hc := _pick(row, 66, "Handicap: max HP of every unit and building")
	for h in HANDICAPS:
		hc.add_item("%d%%" % h)
	hc.select(maxi(0, HANDICAPS.find(int(s.get("handicap_hp_pct", 100)))))
	hc.item_selected.connect(func(k: int) -> void: _put("handicap_hp_pct", HANDICAPS[k], "handicap %d%%" % HANDICAPS[k]))
	var start := _pick(row, 58, "Start location (numbers on the map)")
	start.add_item("Auto")
	for k in start_count:
		start.add_item(str(k + 1))
	start.select(int(s.get("start_location", -1)) + 1)
	start.item_selected.connect(func(k: int) -> void: _put("start_location", k - 1, "start " + ("auto" if k == 0 else str(k))))
	for c: Control in [team, race, hc, start]:
		c.disabled = not active
	var close := Button.new()
	close.text = "X"
	close.tooltip_text = "Close this slot"
	close.disabled = not active or index == 0 and s["kind"] == "human"
	close.pressed.connect(func() -> void: _kind("closed", ""))
	row.add_child(close)
	_frame(s)
	_syncing = false


func _pick(row: HBoxContainer, w: float, tip: String) -> OptionButton:
	var o := OptionButton.new()
	o.custom_minimum_size.x = w
	o.fit_to_longest_item = false
	o.clip_text = true
	o.tooltip_text = tip
	o.add_theme_font_size_override("font_size", FONT)
	row.add_child(o)
	return o


static func _swatch(c: Color) -> Texture2D:
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(c)
	return ImageTexture.create_from_image(img)


static func _name(s: Dictionary) -> String:
	match str(s["kind"]):
		"human":
			return str(s["name"]) + ("" if int(s["slot"]) == 1 else " (local)")
		"bot":
			return "Computer"
		"open":
			return "Open"
	return "Closed"


static func _status_index(s: Dictionary) -> int:
	for i in STATUS.size():
		if STATUS[i][1] == s["kind"] and (s["kind"] != "bot" or STATUS[i][2] == str(s.get("difficulty", "medium"))):
			return i
	return 2 if s["kind"] == "bot" else 6


func _race_index(s: Dictionary) -> int:
	for i in races.size():
		var r: Dictionary = races[i]
		if r["faction"] == s.get("faction") and (not r["species"] or r["value"] == s.get("species")):
			return i + 1
	return 0


func _on_status(k: int) -> void:
	_kind(STATUS[k][1], STATUS[k][2])


func _kind(kind: String, difficulty: String) -> void:
	if _syncing:
		return
	SlotOps.set_kind(slots, index, kind, difficulty)
	edited.emit("Slot %d set to %s" % [index + 1, STATUS[_status_index(slots[index])][0]])


func _on_race(k: int) -> void:
	var s: Dictionary = slots[index]
	if k == 0:
		s["faction"] = MatchSlots.RANDOM
		s["species"] = MatchSlots.RANDOM
		_put("faction", MatchSlots.RANDOM, "race Random")
		return
	var r: Dictionary = races[k - 1]
	s["species"] = r["value"] if r["species"] else ""
	_put("faction", r["faction"], "race " + str(r["name"]))


func _put(key: String, v: Variant, what: String) -> void:
	if _syncing:
		return
	slots[index][key] = v
	edited.emit("Slot %d %s" % [index + 1, what])


## Gold frame on the local human's row, dim on closed rows.
func _frame(s: Dictionary) -> void:
	var sb := StyleBoxFlat.new()
	sb.set_content_margin_all(3)
	sb.set_corner_radius_all(4)
	sb.bg_color = Color(0.08, 0.06, 0.03, 0.85) if MatchSlots.is_active(s) else Color(0.04, 0.03, 0.02, 0.6)
	if s["kind"] == "human" and int(s["slot"]) == 1:
		sb.border_color = Color("e8c25a")
		sb.set_border_width_all(2)
	add_theme_stylebox_override("panel", sb)
