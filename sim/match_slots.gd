## Lobby slots (MatchSettings.players) as plain data: defaults, validation
## and resolution into sim players. No engine UI here, so the lobby screen,
## the client match setup and headless tests share one set of rules.
##
## Slot dict: {slot (1-based), kind: human|bot|closed|open, name, team (0 =
## none, 1-4), faction (id or "random"), species (id, "" or "random"; the
## lobby picks both at once from one flat race list),
## colour (index), difficulty, personality, handicap_hp_pct (50-100),
## start_location (-1 = auto, else a map start index), ai_enabled}.
##
## Resolution is a pure function of (slots, start count, seed): the first
## human becomes player 0 (the local player), the rest follow in slot order,
## so every peer of a later LAN match builds the same World. Further humans
## are local seats with no controller yet (the network seam fills them).
extends RefCounted

const Rng = preload("rng.gd")

const KINDS: Array[String] = ["human", "bot", "closed", "open"]
const MAX_SLOTS := 8
const MAX_TEAMS := 4
const RANDOM := "random"
const AUTO := -1


static func make_slot(slot: int, kind: String) -> Dictionary:
	return {"slot": slot, "kind": kind, "name": default_name(slot, kind), "team": 0,
		"faction": RANDOM if kind == "bot" else "ants", "species": RANDOM if kind == "bot" else "red_ants",
		"colour": slot - 1, "difficulty": "medium", "personality": "balanced",
		"handicap_hp_pct": 100, "start_location": AUTO, "ai_enabled": kind == "bot"}


static func default_name(slot: int, kind: String) -> String:
	match kind:
		"human":
			return "Player %d" % slot
		"bot":
			return "Bot %d" % slot
	return ""


## Slot 1 human, slot 2 a Normal Balanced bot, the rest closed; one row per
## start location of the map (at most MAX_SLOTS).
static func defaults(start_count: int) -> Array:
	var out: Array = []
	for i in clampi(start_count, 2, MAX_SLOTS):
		out.append(make_slot(i + 1, "human" if i == 0 else ("bot" if i == 1 else "closed")))
	return out


static func is_active(s: Dictionary) -> bool:
	return str(s.get("kind", "")) in ["human", "bot"]


## Active slots in slot order.
static func active(slots: Array) -> Array:
	return slots.filter(func(s: Dictionary) -> bool: return is_active(s))


## Team of an active slot for alliances: 1-4, or a unique id (100 + slot)
## for "none" (free-for-all).
static func team_key(s: Dictionary) -> int:
	var t := int(s.get("team", 0))
	return t if t >= 1 and t <= MAX_TEAMS else 100 + int(s.get("slot", 0))


## "" when the lobby can start, else the reason to show next to START.
## `spectate`: no human is required (watch bots).
static func validate(slots: Array, start_count: int, spectate := false) -> String:
	var act := active(slots)
	if act.size() < 2:
		return "Add at least two players"
	if act.size() > start_count:
		return "This map has only %d start locations" % start_count
	var humans := act.filter(func(s: Dictionary) -> bool: return s["kind"] == "human").size()
	if humans == 0 and not spectate:
		return "Needs a human player (or choose spectate)"
	var teams := {}
	for s: Dictionary in act:
		teams[team_key(s)] = true
	if teams.size() < 2:
		return "Everyone is on one team: split the teams"
	var fixed := {}
	for s: Dictionary in act:
		var loc := int(s.get("start_location", AUTO))
		if loc == AUTO:
			continue
		if loc < 0 or loc >= start_count:
			return "Slot %d: no start location %d" % [s["slot"], loc + 1]
		if fixed.has(loc):
			return "Start location %d is taken twice" % (loc + 1)
		fixed[loc] = true
	return ""


## Sim players from valid slots. `sides`: {faction id: [species ids]}.
## Returns [{player, slot, kind, name, team, faction, species, colour,
## difficulty, personality, handicap_hp_pct, start, ai_enabled}] by player.
static func resolve(slots: Array, start_count: int, sides: Dictionary, seed_value: int) -> Array:
	var act := active(slots)
	var order: Array = act.filter(func(s: Dictionary) -> bool: return s["kind"] == "human")
	order = order.slice(0, 1)
	for s: Dictionary in act:
		if not order.has(s):
			order.append(s)
	var rng := Rng.new(seed_value ^ 0x10bb1e5)
	var used := {}
	for s: Dictionary in order:
		var loc := int(s.get("start_location", AUTO))
		if loc >= 0:
			used[loc] = true
	var flat := races(sides)
	var out: Array = []
	for s: Dictionary in order:
		var r := {"player": out.size(), "slot": int(s["slot"]), "kind": str(s["kind"]),
			"name": str(s.get("name", "")), "team": team_key(s), "colour": int(s.get("colour", s["slot"] - 1)),
			"difficulty": str(s.get("difficulty", "medium")), "personality": str(s.get("personality", "balanced")),
			"handicap_hp_pct": clampi(int(s.get("handicap_hp_pct", 100)), 10, 100),
			"ai_enabled": s["kind"] == "bot" and bool(s.get("ai_enabled", true))}
		var f := str(s.get("faction", RANDOM))
		var sp := str(s.get("species", ""))
		if not sides.has(f):
			# Random race: one pick over the flat list, so every race (Red
			# Ants, Yellow Ants, Spiders) is equally likely.
			var pick: Array = flat[rng.range_int(0, flat.size() - 1)] if not flat.is_empty() else ["", ""]
			f = str(pick[0])
			sp = str(pick[1])
		var list: Array = sides.get(f, [])
		if sp == RANDOM or (not sp.is_empty() and not list.has(sp)):
			sp = str(list[rng.range_int(0, list.size() - 1)]) if not list.is_empty() else ""
		r["faction"] = f
		r["species"] = sp
		var loc := int(s.get("start_location", AUTO))
		if loc < 0:
			loc = 0
			while used.has(loc) and loc < start_count:
				loc += 1
			used[loc] = true
		r["start"] = loc
		out.append(r)
	return out


## Flat [faction, species] race pairs from {faction: [species]}: each
## species is a race, a faction without species is one ("" species).
static func races(sides: Dictionary) -> Array:
	var out: Array = []
	var fs := sides.keys()
	fs.sort()
	for f: String in fs:
		var list: Array = sides[f]
		if list.is_empty():
			out.append([f, ""])
		for sp: String in list:
			out.append([f, sp])
	return out


## Team per player for World.set_teams.
static func team_list(resolved: Array) -> Array:
	return resolved.map(func(r: Dictionary) -> int: return int(r["team"]))


## Rewrites map start locations so player p stands on its chosen start:
## `starts` is the map's original list ({player, x, y, ...}); unused starts
## are dropped so no base spawns there.
static func remap_starts(starts: Array, resolved: Array) -> Array[Dictionary]:
	var by_index := {}
	for s: Dictionary in starts:
		by_index[int(s["player"])] = s
	var out: Array[Dictionary] = []
	for r: Dictionary in resolved:
		if by_index.has(int(r["start"])):
			var d: Dictionary = (by_index[int(r["start"])] as Dictionary).duplicate()
			d["player"] = int(r["player"])
			out.append(d)
	return out
