## Neutral monsters and structures: spawners, destructible obstacles that open
## paths, caches, bosses, death bursts, pulls and rooted plants
## (sim/neutral.gd, docs/NEUTRALS.md).
extends "test_case.gd"

const H = preload("helpers.gd")
const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Command = preload("res://sim/command.gd")
const DataLoader = preload("res://sim/data_loader.gd")
const Fixed = preload("res://sim/fixed.gd")
const Neutral = preload("res://sim/neutral.gd")

const CAMP := 200
const TPS := Fixed.TICK_RATE

static var _data = null


static func _real():
	if _data == null:
		_data = DataLoader.load_dir(DataLoader.default_data_dir())
		assert(_data.is_valid(), "data invalid: %s" % [_data.errors])
	return _data


func _world(seed_value: int = 1, data = null) -> World:
	var w := World.new(data if data != null else _real(), seed_value, 2)
	H.rich(w, 0)
	H.rich(w, 1)
	return w


func _camp(w: World, units: Array, structures: Array = [], extra: Dictionary = {}) -> Dictionary:
	var c := {"id": CAMP, "x": 20.0, "y": 20.0, "guard_radius": 6.0, "difficulty": "medium"}
	c.merge(extra, true)
	w.neutral.add_camp(c)
	var out := {"units": [] as Array[Entity], "structures": [] as Array[Entity]}
	for s: String in structures:
		var b := w.spawn_building(s, -1, H.at(20, 20))
		w.neutral.add_structure(b, CAMP)
		out["structures"].append(b)
	for i in units.size():
		var e := w.spawn_unit(units[i], -1, H.at(17.0 + 1.5 * i, 23.0))
		w.neutral.add_creep(e, CAMP)
		out["units"].append(e)
	return out


func _ids(arr: Array) -> Array[int]:
	var out: Array[int] = []
	for e: Entity in arr:
		out.append(e.id)
	return out


func test_new_neutral_data_loads() -> void:
	var d = _real()
	for id in ["creep_flytrap", "creep_pitcher_plant", "creep_thorn_bush", "creep_sundew", "creep_puffball",
			"creep_mushroom_giant", "creep_bog_slime", "creep_mud_elemental", "creep_treant_stump", "creep_thorn_vine",
			"creep_firefly", "creep_moth", "creep_queen_wasp", "creep_flytrap_behemoth"]:
		check(d.units.has(id), "%s loaded" % id)
	check_eq(d.units["creep_flytrap"].speed, 0, "plants are rooted")
	check_eq(d.units["creep_puffball"].death_ability, "creep_spore_burst", "death ability")
	var nest = d.buildings["neutral_wasp_nest"]
	check(nest.destructible and nest.blocks_pathing, "nest is a blocking destructible")
	check_eq(nest.spawner["unit"], "creep_wasp_drone", "nest spawns drones")
	check_eq(nest.armor_type, "fortified", "fortified armor")
	check(not d.buildings["neutral_honey_pot"].blocks_pathing, "caches do not block")
	check_eq(d.damage_percent("pierce", "fortified"), 40, "damage table has fortified")


func test_plants_close_at_night_and_night_guards_wake() -> void:
	var w := _world()
	var g := _camp(w, ["creep_flytrap", "creep_firefly"])
	var trap: Entity = g["units"][0]
	var fly: Entity = g["units"][1]
	w.neutral.night_override = 0
	check(not w.neutral.is_asleep(trap) and w.neutral.is_asleep(fly), "day: flytrap open, firefly asleep")
	w.neutral.night_override = 1
	check(w.neutral.is_asleep(trap) and not w.neutral.is_asleep(fly), "night: flytrap closed, firefly on guard")


func test_spawner_sends_waves_up_to_its_cap_into_its_camp() -> void:
	var w := _world()
	var g := _camp(w, [], ["neutral_wasp_nest"], {"guard_radius": 2.0})
	var nest: Entity = g["structures"][0]
	w.run(20 * TPS + 1)
	check_eq(w.count_units(-1, "creep_wasp_drone"), 2, "first wave after 20 s")
	var drone: Entity = null
	for e in w.entities():
		if e.type_id == "creep_wasp_drone":
			drone = e
			break
	check_eq(w.neutral.camp_of(drone), CAMP, "spawns join the nest's camp")
	w.run(60 * TPS)
	check_eq(w.count_units(-1, "creep_wasp_drone"), 2, "a calm nest keeps one wave on guard")
	# A fight: waves keep coming up to max_alive. A tanky hero out of the drones' reach keeps it going.
	var hero := w.spawn_unit("hero_queen_ant", 0, H.at(20, 14))
	hero.speed = 0
	hero.hp = 100000
	w.issue(Command.attack(w.tick, 0, _ids([hero]), nest.id))
	w.neutral._alert(w.neutral._camps[CAMP], hero, false)
	w.run(45 * TPS)
	check_eq(w.count_units(-1, "creep_wasp_drone"), 6, "waves up to max_alive while fighting")
	# Kill it: no more waves, even after the drones die.
	w._kill(nest, -1)
	w.step()
	for e in w.entities():
		if e.type_id == "creep_wasp_drone":
			e.alive = false
	w.run(60 * TPS)
	check_eq(w.count_units(-1, "creep_wasp_drone"), 0, "a destroyed nest spawns nothing")


func test_hitting_a_nest_alerts_its_camp_and_waves_join_the_fight() -> void:
	var w := _world()
	var g := _camp(w, ["creep_wasp"], ["neutral_wasp_nest"], {"guard_radius": 2.0})
	var shooter := w.spawn_unit("ant_spitter", 0, H.at(20, 15.5))
	shooter.speed = 0
	w.issue(Command.attack(0, 0, _ids([shooter]), g["structures"][0].id))
	var ev := H.step_until(w, "camp_aggro", 200)
	check_eq(ev.get("camp"), CAMP, "hit on the nest wakes the camp")
	check_eq(w.neutral.creep_state(g["units"][0]), Neutral.State.FIGHT, "the wasp fights")


func test_obstacles_are_not_auto_attacked() -> void:
	var w := _world()
	w.spawn_building("neutral_fallen_log", -1, H.at(10, 10))
	w.spawn_unit("ant_soldier", 0, H.at(10, 13))
	for i in 60:
		w.step()
		check(H.events_of(w, "attack_windup").is_empty(), "idle soldier leaves the log alone")


## A wall with a 3-cell gap, a log in the gap: the shortcut opens once the log dies.
func test_destroying_an_obstacle_opens_the_path() -> void:
	var w := _world()
	var gw := 30
	var passable := PackedByteArray()
	passable.resize(gw * gw)
	passable.fill(1)
	for y in gw:
		if y < 8 or y > 11:
			passable[y * gw + 10] = 0
	var dig := passable.duplicate()
	w.set_terrain(gw, gw, Fixed.SCALE, passable, dig)
	var log := w.spawn_building("neutral_fallen_log", -1, H.at(10.5, 10))
	var runner := w.spawn_unit("ant_worker", 0, H.at(5, 10))
	w.issue(Command.move(0, 0, _ids([runner]), H.at(20, 10)))
	w.run(200)
	check(runner.position.x < Fixed.from_float(10), "the log blocks the gap (x = %d)" % runner.position.x)
	var hero := w.spawn_unit("hero_queen_ant", 0, H.at(8, 13))
	log.hp = 1
	w.issue(Command.attack(w.tick, 0, _ids([hero]), log.id))
	var ev := H.step_until(w, "structure_destroyed", 200)
	check_eq(ev.get("opens_path"), true, "destroyed, path opens")
	w.issue(Command.move(w.tick, 0, _ids([runner]), H.at(20, 10)))
	w.run(200)
	check_eq(runner.position, H.at(20, 10), "walks through the shortcut")


func test_cache_pays_bounty_and_rolls_its_loot() -> void:
	var w := H.with_rules(_world(), {"loot": true})
	var pot := w.spawn_building("neutral_crystal_cache", -1, H.at(20, 20))
	var hero := w.spawn_unit("hero_queen_ant", 0, H.at(22, 20))
	var minerals: int = w.players[0]["minerals"]
	pot.hp = 1
	w.issue(Command.attack(0, 0, _ids([hero]), pot.id))
	var ev := H.step_until(w, "pickup_dropped", 200)
	check_eq(ev.get("source"), "neutral_crystal_cache", "its loot table rolls (cache:large)")
	check(w.players[0]["minerals"] >= minerals + 300, "mineral bounty")


func test_caches_do_not_block_movement() -> void:
	var w := _world()
	w.spawn_building("neutral_honey_pot", -1, H.at(10, 10))
	var u := w.spawn_unit("ant_worker", 0, H.at(5, 10))
	w.issue(Command.move(0, 0, _ids([u]), H.at(10, 10)))
	w.run(100)
	check_eq(u.position, H.at(10, 10), "walks onto the cache's spot")


func test_spawner_structure_gives_xp_and_bounty() -> void:
	var w := _world()
	var mound := w.spawn_building("neutral_ant_mound", -1, H.at(20, 20))
	var hero := w.spawn_unit("hero_queen_ant", 0, H.at(23, 20))
	var food: int = w.players[0]["food"]
	mound.hp = 1
	w.issue(Command.attack(0, 0, _ids([hero]), mound.id))
	H.step_until(w, "structure_destroyed", 200)
	check_eq(w.players[0]["food"], food + 50, "food bounty")
	check_eq(w.heroes.record_of(hero).xp, 100, "structure XP to the hero")


func test_boss_drops_loot_with_xp_and_bounty() -> void:
	var w := H.with_rules(_world(), {"loot": true})
	var g := _camp(w, ["creep_flytrap_behemoth"], [], {"difficulty": "boss"})
	var boss: Entity = g["units"][0]
	var hero := w.spawn_unit("hero_queen_ant", 0, boss.position + H.at(2.5, 0))
	var food: int = w.players[0]["food"]
	boss.hp = 1
	w.issue(Command.attack(0, 0, _ids([hero]), boss.id))
	var drops := 0
	for t in 200:
		w.step()
		drops += H.events_of(w, "pickup_dropped").size()
		if not H.events_of(w, "camp_cleared").is_empty():
			break
	check(drops > 0, "the boss and its camp drop loot (creep_huge and camp:boss tables)")
	check_eq(w.players[0]["food"], food + 34, "boss bounty")
	check_eq(w.heroes.record_of(hero).xp, 340 * 120 / 100, "boss XP")


func test_puffball_bursts_into_a_poison_cloud() -> void:
	var w := _world()
	var g := _camp(w, ["creep_puffball"])
	var puff: Entity = g["units"][0]
	var near := w.spawn_unit("ant_soldier", 0, puff.position + H.at(1.5, 0))
	var far := w.spawn_unit("ant_soldier", 0, puff.position + H.at(9, 0))
	near.speed = 0
	far.speed = 0
	puff.hp = 1
	w.issue(Command.attack(0, 0, _ids([near]), puff.id))
	var ev := H.step_until(w, "death_burst", 100)
	check_eq(ev.get("ability"), "creep_spore_burst", "bursts on death")
	var hp := near.hp
	w.issue(Command.stop(w.tick, 0, _ids([near, far])))
	w.run(2 * TPS)
	check(near.hp < hp, "the cloud poisons what stood next to it (%d -> %d)" % [hp, near.hp])
	check_eq(far.hp, w.max_hp(far), "out of the cloud: untouched")


func test_pitcher_plant_pulls_its_victim_in() -> void:
	var w := _world()
	var g := _camp(w, ["creep_pitcher_plant"])
	var plant: Entity = g["units"][0]
	var prey := w.spawn_unit("ant_worker", 0, plant.position + H.at(4.5, 0))
	prey.speed = 0
	var before := Fixed.dist(prey.position, plant.position)
	var ev := H.step_until(w, "knocked_back", 200)
	check_eq(ev.get("id"), prey.id, "the lure lands")
	check(Fixed.dist(prey.position, plant.position) < before, "pulled toward the pitcher")
	check_eq(plant.position, H.at(17, 23), "the plant itself never moves")


func test_rooted_plant_ignores_what_it_cannot_reach() -> void:
	var w := _world()
	var g := _camp(w, ["creep_flytrap"])
	var trap: Entity = g["units"][0]
	var scout := w.spawn_unit("ant_worker", 0, trap.position + H.at(4, 0))
	scout.speed = 0
	w.run(60)
	check_eq(trap.position, H.at(17, 23), "stays rooted")
	check(scout.hp == w.max_hp(scout), "cannot bite what is out of reach")
	check(H.events_of(w, "creep_returning").is_empty(), "no return loop for rooted plants")


func test_queen_wasp_calls_drones_while_fighting() -> void:
	var w := _world()
	var g := _camp(w, ["creep_queen_wasp"], [], {"difficulty": "boss"})
	var hero := w.spawn_unit("hero_queen_ant", 0, g["units"][0].position + H.at(3, 0))
	hero.speed = 0
	var ev := H.step_until(w, "summoned", 200)
	check_eq(ev.get("unit"), "creep_wasp_drone", "drones called")
	check_eq(w.count_units(-1, "creep_wasp_drone"), 3, "three of them")


func test_bramble_regrows_after_its_timer() -> void:
	var w := _world()
	var b := w.spawn_building("neutral_bramble", -1, H.at(20, 20))
	w._kill(b, -1)
	w.neutral.tick()
	w.run(179 * TPS)
	check(w.entities().filter(func(e: Entity) -> bool: return e.type_id == "neutral_bramble").is_empty(), "still cleared")
	var ev := H.step_until(w, "structure_regrown", 2 * TPS)
	check_eq(ev.get("type_id"), "neutral_bramble", "regrew after 180 s")
	check_eq(ev.get("pos"), H.at(20, 20), "in the same place")


func test_camp_with_structures_clears_only_when_both_are_gone() -> void:
	var w := _world()
	var g := _camp(w, ["creep_rogue_ant"], ["neutral_ant_mound"], {"respawn": 5.0})
	var hero := w.spawn_unit("hero_queen_ant", 0, H.at(23, 20))
	g["units"][0].hp = 1
	w.issue(Command.attack(0, 0, _ids([hero]), g["units"][0].id))
	H.step_until(w, "bounty", 100)
	check(H.events_of(w, "camp_cleared").is_empty(), "the mound still stands")
	g["structures"][0].hp = 1
	w.issue(Command.attack(w.tick, 0, _ids([hero]), g["structures"][0].id))
	var ev := H.step_until(w, "camp_cleared", 200)
	check_eq(ev.get("camp"), CAMP, "cleared with the mound")
	w.issue(Command.move(w.tick, 0, _ids([hero]), H.at(60, 20)))
	ev = H.step_until(w, "camp_respawned", 10 * TPS)
	check(not ev.is_empty(), "camp respawns")
	check_eq(w.neutral.structures().size(), 1, "the mound comes back with the camp")


func test_structures_and_spawners_are_deterministic() -> void:
	var hashes: Array[int] = []
	for i in 2:
		var w := _world(9)
		_camp(w, ["creep_flytrap", "creep_puffball", "creep_puffball"], ["neutral_wasp_nest"])
		w.spawn_building("neutral_bramble", -1, H.at(40, 40))
		var army: Array[Entity] = [w.spawn_unit("hero_queen_ant", 0, H.at(40, 20))]
		for k in 4:
			army.append(w.spawn_unit("ant_soldier", 0, H.at(40, 22 + k)))
		w.issue(Command.attack_move(5, 0, _ids(army), H.at(20, 20)))
		w.run(90 * TPS)
		hashes.append(w.state_hash())
	check_eq(hashes[0], hashes[1], "same seed and commands, same hash")


## On Grand Meadow the fallen log is the only ford across the pond stream.
func test_grand_meadow_ford_log_blocks_until_destroyed() -> void:
	const MapData = preload("res://sim/map_data.gd")
	const MapSetup = preload("res://sim/map_setup.gd")
	var path := ProjectSettings.globalize_path("res://").path_join("../maps/grand_meadow.json").simplify_path()
	var m: MapData = MapData.load_file(path)
	var w := World.new(_real(), 1, 2)
	MapSetup.populate(w, m, {0: "ants", 1: "spiders"}, MapSetup.read_faction_starts(DataLoader.default_data_dir()))
	var log: Entity = null
	for e in w.entities():
		if e.type_id == "neutral_fallen_log" and Fixed.dist(e.position, H.at(80.5, 151)) < 100:
			log = e
	check(log != null, "ford log placed")
	# Straight across the ford, perpendicular to the stream.
	var a := H.at(79.0, 146.2)
	# (82, 155.8) is water: the far bank is x 74..82 at this row.
	var b := H.at(80.0, 155.8)
	var u := w.spawn_unit("ant_worker", 0, a)
	w.issue(Command.move(0, 0, _ids([u]), b))
	w.run(150)
	check(u.position.y < Fixed.from_float(151), "the log blocks the ford (at %s)" % u.position)
	w._kill(log, u.id)
	w.step()
	# A fresh worker: the blocked one may have gone round the lake through a
	# creep camp (a real detour, and often a death).
	var v := w.spawn_unit("ant_worker", 0, a)
	w.issue(Command.move(w.tick, 0, _ids([v]), b))
	w.run(150)
	check(Fixed.dist(v.position, b) <= Fixed.SCALE / 10, "across once the log is gone (at %s)" % v.position)
