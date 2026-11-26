## A headless bot-vs-bot match on a real map: the same setup the client does
## (factions or species per player, map bounds, map tunnels), two Bots, and a
## loop to a winner or a tick cap. Collects what tests and reports need:
## winner, ticks, rejected commands per player, the final state hash and the
## bot's think time.
##
##   var m = BotMatch.new(data, ai_data, map, {0: {"faction": "ants", "difficulty": "hard"},
##       1: {"faction": "spiders", "difficulty": "easy"}}, seed)
##   var result = m.run(36000)
extends RefCounted

const Fixed = preload("../fixed.gd")
const GameData = preload("../game_data.gd")
const World = preload("../world.gd")
const MapData = preload("../map_data.gd")
const MapSetup = preload("../map_setup.gd")
const Bot = preload("bot.gd")

var world: World
var map: MapData
var bots: Dictionary = {}
var errors: Array[String] = []
## Total microseconds spent in think() per player (wall time; reporting only,
## never fed back into decisions).
var think_usec: Dictionary = {}


## `players`: player -> {"faction" (or species id), "difficulty", "personality"}.
func _init(data: GameData, ai_data, map_data: MapData, players: Dictionary, seed_value: int,
		faction_starts: Dictionary = {}) -> void:
	map = map_data
	world = World.new(data, seed_value, maxi(map.players, 2))
	var factions := {}
	var species := {}
	for p: int in players:
		var f := str(players[p].get("faction", "ants"))
		if data.species.has(f):
			species[p] = f
			f = str(data.species[f])
		factions[p] = f
	if faction_starts.is_empty():
		faction_starts = MapSetup.read_faction_starts(ProjectSettings.globalize_path("res://").path_join("../data").simplify_path())
	var res := MapSetup.populate(world, map, factions, faction_starts)
	errors.assign(res["errors"])
	_link_tunnels(res["entity_ids"])
	var size := map.world_size()
	world.map_bounds = Rect2i(0, 0, Fixed.from_float(size.x), Fixed.from_float(size.y))
	var ps := players.keys()
	ps.sort()
	for p: int in ps:
		var opts: Dictionary = players[p].duplicate()
		opts["ai_data"] = ai_data
		opts["faction"] = factions[p]
		opts["species"] = species.get(p, "")
		opts["seed"] = seed_value
		opts["enemy_start"] = start_of(map, _enemy_of(p, ps))
		var m := map
		opts["height_at"] = func(v: Vector2) -> float: return m.height_at(v)
		bots[p] = Bot.new(world, p, opts)
		think_usec[p] = 0


static func _enemy_of(p: int, ps: Array) -> int:
	for q: int in ps:
		if q != p:
			return q
	return p


static func start_of(m: MapData, player: int) -> Vector2i:
	for s in m.start_locations:
		if int(s["player"]) == player:
			return Vector2i(Fixed.from_float(float(s["x"])), Fixed.from_float(float(s["y"])))
	var c := m.world_size() / 2.0
	return Vector2i(Fixed.from_float(c.x), Fixed.from_float(c.y))


func _link_tunnels(entity_ids: Dictionary) -> void:
	for b in map.buildings:
		if not b.has("tunnel_id") or not b.has("linked_to"):
			continue
		var a = world.get_entity(int(entity_ids.get(b["id"], -1)))
		var c = world.get_entity(int(entity_ids.get(b["linked_to"], -1)))
		if a == null or c == null or a.id > c.id:
			continue
		if world.data.buildings[a.type_id].is_tunnel() and world.data.buildings[c.type_id].is_tunnel():
			world.link_tunnels(a, c)


## One tick: every bot thinks, then the world steps.
func step() -> void:
	var ps := bots.keys()
	ps.sort()
	for p: int in ps:
		var t0 := Time.get_ticks_usec()
		bots[p].think()
		think_usec[p] += Time.get_ticks_usec() - t0
	world.step()


## Plays until someone wins or `max_ticks`. Rejected commands are counted
## from the world's events per player.
func run(max_ticks: int) -> Dictionary:
	var rejected := {}
	var reasons := {}
	for p: int in bots:
		rejected[p] = 0
	while world.tick < max_ticks and not world.game_over:
		step()
		for ev: Dictionary in world.events:
			if ev["type"] == "rejected":
				var p := int(ev.get("player", -1))
				if rejected.has(p):
					rejected[p] += 1
					var key := str(ev.get("reason", ""))
					reasons[key] = int(reasons.get(key, 0)) + 1
	return {"winner": world.winner if world.game_over else -1, "ticks": world.tick, "rejected": rejected,
		"reasons": reasons, "hash": world.state_hash(), "think_usec": think_usec.duplicate()}
