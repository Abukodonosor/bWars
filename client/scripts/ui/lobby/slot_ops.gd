## Lobby slot operations as pure functions over the slot array (sim/
## match_slots.gd dicts): add a player, fill with bots, balance teams,
## randomize, team presets, fit to a new map and Quick Match. The screen
## calls these and redraws; nothing here touches nodes.
extends RefCounted

const MatchSlots = preload("res://sim/match_slots.gd")
const Palette = preload("res://scripts/ui/lobby/lobby_palette.gd")

## Team presets: label -> teams of the active slots in order (0 = FFA).
const PRESETS := {"1v1": [1, 2], "2v2": [1, 1, 2, 2], "3v3": [1, 1, 1, 2, 2, 2],
	"4v4": [1, 1, 1, 1, 2, 2, 2, 2], "FFA": [], "1 vs 3 bots": [1, 2, 2, 2]}
const MODES: Array[String] = ["1v1", "2v2", "3v3", "4v4", "FFA"]


## Opens the first Closed/Open slot as `kind`; returns its index or -1.
static func add_player(slots: Array, kind: String, difficulty := "medium") -> int:
	for i in slots.size():
		if not MatchSlots.is_active(slots[i]):
			set_kind(slots, i, kind, difficulty)
			return i
	return -1


## Switches a slot's kind, keeping its team, race and handicap.
static func set_kind(slots: Array, i: int, kind: String, difficulty := "") -> void:
	var s: Dictionary = slots[i]
	var was_active := MatchSlots.is_active(s)
	s["kind"] = kind
	s["name"] = MatchSlots.default_name(int(s["slot"]), kind)
	s["ai_enabled"] = kind == "bot"
	if not difficulty.is_empty():
		s["difficulty"] = difficulty
	if not was_active and MatchSlots.is_active(s):
		s["colour"] = Palette.free_index(slots, int(s["slot"]))


static func fill_bots(slots: Array, difficulty := "medium") -> void:
	while add_player(slots, "bot", difficulty) >= 0:
		pass


## Alternating teams 1, 2, 1, 2 ... over the active slots (two even sides).
static func balance_teams(slots: Array) -> void:
	var n := 0
	for s: Dictionary in slots:
		if MatchSlots.is_active(s):
			s["team"] = 1 + n % 2
			n += 1


## Random race and colour shuffle for every active bot (seeded: repeatable).
static func randomize_bots(slots: Array, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for s: Dictionary in slots:
		if s["kind"] == "bot":
			s["faction"] = MatchSlots.RANDOM
			s["species"] = MatchSlots.RANDOM
			s["personality"] = ["balanced", "rusher", "turtle", "macro", "harasser"][rng.randi_range(0, 4)]


## Applies a team preset: opens or closes slots to the preset's size (bots
## fill new seats) and sets teams. Returns "" or why it does not fit.
static func apply_preset(slots: Array, preset: String, difficulty := "medium") -> String:
	var teams: Array = PRESETS.get(preset, [])
	var want := teams.size() if not teams.is_empty() else slots.size()
	if want > slots.size():
		return "%s needs a map with %d start locations" % [preset, want]
	var active := 0
	for i in slots.size():
		if active < want:
			if not MatchSlots.is_active(slots[i]):
				set_kind(slots, i, "bot", difficulty)
			slots[i]["team"] = int(teams[active]) if not teams.is_empty() else 0
			active += 1
		elif MatchSlots.is_active(slots[i]):
			set_kind(slots, i, "closed")
	return ""


## Slots for a new map with `start_count` starts, keeping each slot's
## settings where the slot still exists; extra slots are Closed and fixed
## start locations the map lacks fall back to auto.
static func fit_to_map(slots: Array, start_count: int) -> Array:
	var n := clampi(start_count, 2, MatchSlots.MAX_SLOTS)
	var out: Array = []
	for i in n:
		var s: Dictionary = (slots[i] as Dictionary).duplicate() if i < slots.size() else MatchSlots.make_slot(i + 1, "closed")
		if int(s.get("start_location", -1)) >= start_count:
			s["start_location"] = MatchSlots.AUTO
		out.append(s)
	return out


## Player count of a mode ("FFA" uses `ffa_count`).
static func mode_count(mode: String, ffa_count: int) -> int:
	return clampi(ffa_count, 2, MatchSlots.MAX_SLOTS) if mode == "FFA" else (PRESETS[mode] as Array).size()


## Quick Match: a random map that has enough starts, you plus bots at
## `difficulty`, random races, the mode's teams. Returns {"map": entry,
## "slots": [...]} or {"error": why}. `maps`: menu_choices map entries.
static func quick_match(maps: Array, mode: String, ffa_count: int, difficulty: String, seed_value: int) -> Dictionary:
	var need := mode_count(mode, ffa_count)
	var fits := maps.filter(func(m: Dictionary) -> bool: return int(m.get("players", 2)) >= need)
	if fits.is_empty():
		return {"error": "No map has %d start locations" % need}
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var map: Dictionary = fits[rng.randi_range(0, fits.size() - 1)]
	var slots := MatchSlots.defaults(int(map["players"]))
	slots[0]["faction"] = MatchSlots.RANDOM
	slots[0]["species"] = MatchSlots.RANDOM
	var why := apply_preset(slots, mode, difficulty)
	if mode == "FFA":
		for i in slots.size():
			set_kind(slots, i, ("human" if i == 0 else "bot") if i < need else "closed", difficulty)
			slots[i]["team"] = 0
	randomize_bots(slots, seed_value)
	return {"error": why} if not why.is_empty() else {"map": map, "slots": slots}
