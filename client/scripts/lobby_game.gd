## Builds an N-player match from lobby slots (--lobby, MatchSettings.players)
## for game.gd: resolves the slots (sim/match_slots.gd), moves each player to
## its start location, sets teams, handicap and colours, and makes one bot
## per Computer slot, all driven by one round-robin BotScheduler.
## Without --lobby every function is a no-op and the 1v1 path runs as before.
extends RefCounted

const Parked = preload("res://scripts/parked_factions.gd")
const Fixed = preload("res://sim/fixed.gd")
const MapData = preload("res://sim/map_data.gd")
const MatchSlots = preload("res://sim/match_slots.gd")
const Teams = preload("res://sim/teams.gd")
const Bot = preload("res://sim/ai/bot.gd")
const BotScheduler = preload("res://sim/ai/bot_scheduler.gd")
const EntityViews = preload("res://scripts/entity_views.gd")
const Palette = preload("res://scripts/ui/lobby/lobby_palette.gd")


## {faction id: [species ids]} from the loaded data (Random picks from it).
static func sides(data) -> Dictionary:
	var out := {}
	for f: String in data.factions:
		if not Parked.is_parked(f):
			out[f] = []
	for sp: String in data.species:
		var f := str(data.species[sp])
		if out.has(f):
			(out[f] as Array).append(sp)
	for f: String in out:
		(out[f] as Array).sort()
	return out


## Resolved players for `--lobby=<json>`, or [] for a classic match. Also
## resets the colour override so a later 1v1 uses the default colours.
static func resolve(lobby_flag: String, data, map: MapData, seed_value: int) -> Array:
	EntityViews.color_override.clear()
	if lobby_flag.is_empty() or map == null:
		return []
	var j: Variant = JSON.parse_string(lobby_flag)
	if not j is Dictionary or not (j as Dictionary).get("players") is Array:
		push_warning("lobby: unreadable --lobby value")
		return []
	var slots: Array = j["players"]
	var starts := map.start_locations.size()
	var why := MatchSlots.validate(slots, starts, bool(j.get("spectate", false)))
	if not why.is_empty():
		push_warning("lobby: %s" % why)
		return []
	var out := MatchSlots.resolve(slots, starts, sides(data), seed_value)
	map.start_locations = MatchSlots.remap_starts(map.start_locations, out)
	for r: Dictionary in out:
		EntityViews.color_override.append(Palette.color(int(r["colour"])))
	return out


## Faction per player for MapSetup.populate; fills `species` (game.gd's array).
static func factions(resolved: Array, species: Array[String]) -> Dictionary:
	var out := {}
	species.resize(resolved.size())
	for r: Dictionary in resolved:
		out[int(r["player"])] = str(r["faction"])
		species[int(r["player"])] = str(r["species"])
	return out


## Teams and handicap on a fresh World (before populate, so the handicap
## applies to the starting units too).
static func apply(world, resolved: Array) -> void:
	world.set_teams(MatchSlots.team_list(resolved))
	var hc: Array[int] = []
	for r: Dictionary in resolved:
		hc.append(int(r["handicap_hp_pct"]))
	world.handicap = hc


## One bot per Computer slot (and per seat in a spectated lobby's player 0),
## each aimed at the nearest enemy start. Returns the scheduler; game.gd
## keeps it and calls think(tick) once per sim step.
static func make_bots(world, map: MapData, resolved: Array, seed_value: int) -> BotScheduler:
	var sched := BotScheduler.new()
	for r: Dictionary in resolved:
		if not bool(r["ai_enabled"]):
			continue
		var p := int(r["player"])
		var theirs := nearest_enemy_start(world, map, p)
		sched.add(Bot.new(world, p, {"difficulty": str(r["difficulty"]), "personality": str(r["personality"]),
			"faction": str(r["faction"]), "species": str(r["species"]), "seed": seed_value + p,
			"enemy_start": Vector2i(Fixed.from_float(theirs.x), Fixed.from_float(theirs.y)),
			"height_at": func(v: Vector2) -> float: return map.height_at(v)}))
	return sched


static func nearest_enemy_start(world, map: MapData, p: int) -> Vector2:
	var mine := _start(map, p)
	var best := map.world_size() / 2.0
	var best_d := INF
	for q: int in Teams.enemies_of(world, p):
		var s := _start(map, q)
		if s.x >= 0.0 and mine.distance_to(s) < best_d:
			best_d = mine.distance_to(s)
			best = s
	return best


static func _start(map: MapData, p: int) -> Vector2:
	for s in map.start_locations:
		if int(s["player"]) == p:
			return Vector2(s["x"], s["y"])
	return Vector2(-1, -1)


## Display name per player ("" when not a lobby match), for the HUD list.
static func names(resolved: Array) -> Array[String]:
	var out: Array[String] = []
	for r: Dictionary in resolved:
		var n := str(r["name"])
		if r["kind"] == "human" and int(r["player"]) > 0:
			n += " (local)"
		out.append(n)
	return out
