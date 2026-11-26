extends "res://sim/tests/test_case.gd"

const DataLoader = preload("res://sim/data_loader.gd")
const World = preload("res://sim/world.gd")
const MapData = preload("res://sim/map_data.gd")
const MapSetup = preload("res://sim/map_setup.gd")
const Fixed = preload("res://sim/fixed.gd")
const Playtest = preload("res://editor/playtest/playtest.gd")
const Bot = preload("res://sim/ai/bot.gd")
const Paths = preload("res://editor/core/paths.gd")


func _match(seed_value: int) -> Array:
	var data := DataLoader.load_dir(Paths.data_dir())
	var map: MapData = MapData.load_file(Paths.maps_dir().path_join("twin_hollows.json"))
	var world := World.new(data, seed_value, 2)
	var factions := {0: "ants", 1: "spiders"}
	MapSetup.populate(world, map, factions, MapSetup.read_faction_starts(Paths.data_dir()))
	Playtest.add_sandbox_buildings(world, map, factions)
	var ai := Playtest.make_bot(world, map, 1, 0, "hard", "balanced", "spiders", "", seed_value)
	return [world, ai]


## What "Play from here" runs: the bot must actually play the mutation economy.
## (It keeps a worker floor before mutating, so this allows two and a half minutes.)
func test_ai_gathers_and_mutates_on_the_shipped_map() -> void:
	var m := _match(3)
	var world: World = m[0]
	var ai: Bot = m[1]
	var mutated := false
	for i in 150 * Fixed.TICK_RATE:
		ai.think()
		world.step()
		for ev in world.events:
			if ev["type"] == "mutated" and world.get_entity(ev["to_id"]) != null and world.get_entity(ev["to_id"]).owner == 1:
				mutated = true
	check(world.players[1]["food"] + world.players[1]["minerals"] > 0 or mutated, "AI banked resources")
	check(mutated, "AI mutated a worker in time (last: %s)" % ai.last_action)


func test_test_match_is_deterministic() -> void:
	var hashes: Array[int] = []
	for i in 2:
		var m := _match(5)
		for t in 600:
			m[1].think()
			m[0].step()
		hashes.append(m[0].state_hash())
	check_eq(hashes[0], hashes[1], "same seed, same match")
