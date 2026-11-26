## Sandbox debug commands (sim/sandbox.gd): each cheat, that they are dead
## outside sandbox mode, and the snapshot round trip.
extends "test_case.gd"

const H = preload("helpers.gd")
const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")
const World = preload("res://sim/world.gd")
const Sandbox = preload("res://sim/sandbox.gd")
const DataLoader = preload("res://sim/data_loader.gd")
const MapData = preload("res://sim/map_data.gd")
const MapSetup = preload("res://sim/map_setup.gd")

const QUEEN := "hero_test_queen"


func _world(sandbox := true) -> World:
	var w := World.new(H.hero_data(), 3, 2, sandbox)
	w.spawn_building("ant_hive", 0, H.at(0, 0))
	w.spawn_building("ant_hive", 1, H.at(60, 0))
	return w


func _do(w: World, c: Command) -> void:
	w.issue(c)
	w.step()


func _rejected(w: World) -> Array[Dictionary]:
	return H.events_of(w, "rejected")


func test_spawn_units_buildings_and_heroes() -> void:
	var w := _world()
	_do(w, Command.debug_spawn(w.tick, 0, "ant_soldier", 1, H.at(20, 20), 3))
	var ev: Array[Dictionary] = H.events_of(w, "debug_spawned")
	check_eq(ev.size(), 1, "spawn event")
	check_eq(H.ids_of(w, 1, "ant_soldier").size(), 3, "three enemy soldiers")
	var spots := {}
	for id in H.ids_of(w, 1, "ant_soldier"):
		spots[w.get_entity(id).position] = true
	check_eq(spots.size(), 3, "spread to free spots")
	_do(w, Command.debug_spawn(w.tick, 0, "chitin_forge", 0, H.at(10, -10)))
	var forge := w.get_entity(H.first_id(w, 0, "chitin_forge"))
	check(forge != null and not forge.constructing, "finished building")
	_do(w, Command.debug_spawn(w.tick, 0, QUEEN, 0, H.at(5, 5)))
	check(w.heroes.record_of(w.get_entity(H.first_id(w, 0, QUEEN))) != null, "hero has a record")
	_do(w, Command.debug_spawn(w.tick, 0, "no_such_unit", 0, H.at(5, 5)))
	check_eq(_rejected(w).size(), 1, "unknown id rejected")
	_do(w, Command.debug_spawn(w.tick, 0, "ant_soldier", 7, H.at(5, 5)))
	check_eq(_rejected(w).size(), 1, "bad owner rejected")


func test_hero_level_and_points() -> void:
	var w := _world()
	_do(w, Command.debug_spawn(w.tick, 0, QUEEN, 0, H.at(5, 5)))
	var q := w.get_entity(H.first_id(w, 0, QUEEN))
	var hp1 := w.max_hp(q)
	_do(w, Command.debug_hero_level(w.tick, 0, q.id, 6))
	var r = w.heroes.record_of(q)
	check_eq(r.level, 6, "raised to 6")
	check_eq(r.points, 6, "a point per level")
	check(w.max_hp(q) > hp1, "stats grew")
	check(H.has_event(w, "hero_level_up"), "normal level-up events")
	_do(w, Command.debug_skill_points(w.tick, 0, q.id, 3))
	check_eq(r.points, 9, "points given")
	_do(w, Command.debug_hero_level(w.tick, 0, q.id, 99))
	check_eq(r.level, w.heroes.def_of(r).max_level, "clamped to max level")
	_do(w, Command.debug_hero_level(w.tick, 0, q.id, 2))
	check_eq(_rejected(w).size(), 1, "lowering rejected")
	_do(w, Command.debug_hero_level(w.tick, 0, H.first_id(w, 0, "ant_hive"), 3))
	check_eq(_rejected(w).size(), 1, "not a hero")


func test_instant_build_and_training() -> void:
	var w := _world()
	H.rich(w, 0)
	_do(w, Command.debug_instant_build(w.tick, 0, true))
	var worker := w.spawn_unit("ant_worker", 0, H.at(4, 6))
	w.issue(Command.build(w.tick, 0, worker.id, "chitin_forge", H.at(12, 6)))
	var started := H.step_until(w, "construction_started", 400)
	check(not started.is_empty(), "foundation laid")
	var t0 := w.tick
	var done := H.step_until(w, "construction_finished", 5)
	check(not done.is_empty(), "finished within a tick or two (took %d)" % (w.tick - t0))
	var hive := H.first_id(w, 0, "ant_hive")
	w.issue(Command.train(w.tick, 0, hive, "ant_worker"))
	check(not H.step_until(w, "trained", 3).is_empty(), "training is instant too")


func test_instant_mutation() -> void:
	var w := _world()
	H.rich(w, 0)
	var forge := w.spawn_building("chitin_forge", 0, H.at(8, 0))
	var worker := w.spawn_unit("ant_worker", 0, H.at(8, 5))
	_do(w, Command.debug_instant_mutation(w.tick, 0, true))
	w.issue(Command.mutate(w.tick, 0, worker.id, forge.id))
	check(not H.step_until(w, "mutation_started", 300).is_empty(), "entered")
	check(not H.step_until(w, "mutated", 3).is_empty(), "mutated at once")


func test_resources_and_unlimited() -> void:
	var w := _world()
	_do(w, Command.debug_resources(w.tick, 0, 0, 1000))
	check_eq(w.players[0]["food"], 1000, "food added")
	check_eq(w.players[0]["minerals"], 1000, "minerals added")
	_do(w, Command.debug_unlimited(w.tick, 0, 0, true))
	check_eq(w.players[0]["food"], Sandbox.UNLIMITED_AMOUNT, "topped up")
	w.players[0]["food"] = 5  # spent
	w.step()
	check_eq(w.players[0]["food"], Sandbox.UNLIMITED_AMOUNT, "refilled every tick")
	_do(w, Command.debug_unlimited(w.tick, 0, 0, false))
	w.players[0]["food"] = 5
	w.step()
	check_eq(w.players[0]["food"], 5, "off again")


func test_god_mode_kill_remove_heal() -> void:
	var w := _world()
	var a := w.spawn_unit("ant_soldier", 0, H.at(20, 0))
	var b := w.spawn_unit("ant_soldier", 0, H.at(22, 0))
	_do(w, Command.debug_god(w.tick, 0, [a.id] as Array[int], true))
	w.combat._damage(-1, w.data.units["ant_soldier"], a, false)
	w.abilities.deal_damage(null, a, 100000, "")
	w.step()
	check(a.alive and a.hp == w.max_hp(a), "god unit survives at full HP")
	_do(w, Command.debug_set_hp(w.tick, 0, [b.id] as Array[int], 25))
	check_eq(b.hp, w.max_hp(b) / 4, "hp set")
	_do(w, Command.debug_heal_all(w.tick, 0))
	check_eq(b.hp, w.max_hp(b), "healed")
	_do(w, Command.debug_kill(w.tick, 0, [a.id] as Array[int]))
	check(w.get_entity(a.id) == null, "kill beats god mode")
	check(H.events_of(w, "died").size() == 1, "kill is a death")
	_do(w, Command.debug_remove(w.tick, 0, [b.id] as Array[int]))
	check(w.get_entity(b.id) == null, "removed")
	check(H.events_of(w, "died").is_empty() and H.has_event(w, "removed"), "remove is not a death")


func test_clear_enemy_does_not_end_the_match() -> void:
	var w := _world()
	w.spawn_unit("ant_soldier", 1, H.at(60, 6))
	w.spawn_unit("ant_soldier", -1, H.at(30, 30))
	_do(w, Command.debug_clear_enemy(w.tick, 0))
	w.step()
	var left := 0
	for e in w.entities():
		if e.owner == 1:
			left += 1
	check_eq(left, 0, "enemy gone")
	check_eq(H.ids_of(w, -1, "ant_soldier").size(), 1, "neutrals stay")
	check(not w.game_over, "a sandbox never ends")


func test_passive_dummies_do_not_fight() -> void:
	var w := _world()
	var mine := w.spawn_unit("ant_soldier", 0, H.at(30, 0))
	var dummy := w.spawn_unit("ant_soldier", 1, H.at(31, 0))
	_do(w, Command.debug_passive(w.tick, 0, 1, true))
	w.issue(Command.attack(w.tick, 0, [mine.id] as Array[int], dummy.id))
	w.run(1200)
	check(mine.alive and mine.hp == w.max_hp(mine), "dummy never hit back")
	check(not dummy.alive, "dummy died")
	# Control: the same fight without the switch hurts both sides.
	var w2 := _world()
	var mine2 := w2.spawn_unit("ant_soldier", 0, H.at(30, 0))
	var foe := w2.spawn_unit("ant_soldier", 1, H.at(31, 0))
	w2.issue(Command.attack(w2.tick, 0, [mine2.id] as Array[int], foe.id))
	w2.run(300)
	check(not mine2.alive or mine2.hp < w2.max_hp(mine2), "an active enemy fights back")


func test_disabled_outside_sandbox() -> void:
	var w := _world(false)
	var h0 := w.state_hash()
	var ids: Array[int] = [H.first_id(w, 1, "ant_hive")]
	for c: Command in [Command.debug_spawn(0, 0, "ant_soldier", 0, H.at(10, 10), 5),
			Command.debug_resources(0, 0, 0, 1000), Command.debug_unlimited(0, 0, 0, true),
			Command.debug_instant_build(0, 0, true), Command.debug_god(0, 0, ids, true),
			Command.debug_kill(0, 0, ids), Command.debug_clear_enemy(0, 0)]:
		w.issue(c)
	w.step()
	check_eq(_rejected(w).size(), 7, "every debug command rejected")
	check_eq(H.ids_of(w, 0, "ant_soldier").size(), 0, "nothing spawned")
	check_eq(w.players[0]["food"], 0, "no resources")
	check(w.get_entity(ids[0]) != null, "nothing killed")
	check(w.debug == null, "no sandbox state")
	# Same hash as a world that never saw them (debug commands touch nothing).
	var plain := _world(false)
	plain.step()
	check_eq(w.state_hash(), plain.state_hash(), "hash unaffected")
	check(h0 != w.state_hash(), "tick advanced")


func test_command_dict_round_trip() -> void:
	var c: Command = Command.debug_spawn(12, 1, "ant_soldier", 0, H.at(3, -4), 4)
	var d: Command = Command.from_dict(c.to_dict())
	check_eq(d.describe(), c.describe(), "debug spawn")
	var m: Command = Command.move(5, 0, [3, 4] as Array[int], H.at(1, 2), true, true)
	check_eq(Command.from_dict(JSON.parse_string(JSON.stringify(m.to_dict()))).describe(), m.describe(),
		"move through JSON")
	check(Command.from_dict({"type": "NOPE"}) == null, "unknown type")


## Snapshot on the real demo arena with real data: save mid-fight, restore
## into a fresh arena, same hash, and both keep agreeing afterwards.
func test_snapshot_round_trip_on_demo_arena() -> void:
	var a := _arena()
	check(a != null, "arena builds")
	if a == null:
		return
	a.issue(Command.debug_spawn(0, 0, "ant_soldier", 0, H.at(40, 40), 4))
	a.issue(Command.debug_spawn(0, 0, "spider_widow", 1, H.at(52, 40), 3))
	a.issue(Command.debug_instant_build(3, 0, true))
	a.run(10)
	var mine: Array[int] = H.ids_of(a, 0, "ant_soldier")
	a.issue(Command.attack_move(a.tick, 0, mine, H.at(54, 40)))
	a.issue(Command.debug_god(a.tick + 5, 0, [mine[0]] as Array[int], true))
	a.run(140)
	# A late command (scheduled in the past) must replay at the tick it ran.
	a.issue(Command.debug_resources(a.tick - 30, 0, 0, 500))
	a.run(1)
	var snap: Dictionary = JSON.parse_string(JSON.stringify(a.debug.snapshot({"map": "demo_arena"})))
	var b := _arena()
	check_eq(Sandbox.restore(b, snap), "", "restored")
	check_eq(b.tick, a.tick, "same tick")
	check_eq(b.state_hash(), a.state_hash(), "same state")
	a.run(60)
	b.run(60)
	check_eq(b.state_hash(), a.state_hash(), "still in step after restore")
	var bad: Dictionary = snap.duplicate(true)
	bad["hash"] = int(bad["hash"]) + 1
	check(Sandbox.restore(_arena(), bad).begins_with("replay diverged"), "divergence detected")
	check_eq(Sandbox.restore(World.new(a.data, 1, 2), snap), "restore needs a fresh sandbox world", "needs sandbox")


static func _arena() -> World:
	var data := DataLoader.load_dir(DataLoader.default_data_dir())
	var map: MapData = MapData.load_file(ProjectSettings.globalize_path("res://").path_join("../maps/demo_arena.json"))
	if not data.is_valid() or not map.is_valid():
		return null
	var w := World.new(data, 1, 2, true)
	MapSetup.populate(w, map, {0: "ants", 1: "spiders"},
		MapSetup.read_faction_starts(DataLoader.default_data_dir()))
	return w
