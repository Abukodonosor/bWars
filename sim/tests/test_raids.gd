## Neutral raids and roaming hunters (sim/raids.gd, sim/neutral.gd;
## docs/NEUTRALS.md, Raids and pressure).
extends "test_case.gd"

const H = preload("helpers.gd")
const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Command = preload("res://sim/command.gd")
const DataLoader = preload("res://sim/data_loader.gd")
const Fixed = preload("res://sim/fixed.gd")
const Neutral = preload("res://sim/neutral.gd")
const Raids = preload("res://sim/raids.gd")

const TPS := Fixed.TICK_RATE
const MINUTE := 60 * TPS

static var _data = null


static func _real():
	if _data == null:
		_data = DataLoader.load_dir(DataLoader.default_data_dir())
		assert(_data.is_valid(), "data invalid: %s" % [_data.errors])
	return _data


## Fresh data whose wave table holds only the named waves (min_minute 0).
static func _only_waves(ids: Array) -> Variant:
	var d = DataLoader.load_dir(DataLoader.default_data_dir())
	var keep: Array = []
	for w: Dictionary in d.raid_rules["waves"]:
		if ids.has(w["id"]):
			var c := w.duplicate(true)
			c["min_minute"] = 0
			c.erase("min_level")
			c["time"] = "any"
			keep.append(c)
	d.raid_rules["waves"] = keep
	return d


## Two bases on a 128x128 map (raids need one); pressure goes into world.rules.
func _world(pressure: String = "normal", seed_value: int = 1, data = null) -> World:
	var w := World.new(data if data != null else _real(), seed_value, 2)
	w.neutral.set_map_size(Vector2(128, 128))
	w.spawn_building("ant_hive", 0, H.at(20, 20))
	w.spawn_building("spider_nest", 1, H.at(108, 108))
	w.neutral.raids.set_pressure(pressure)
	return w


func _events(w: World, type: String, ticks: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in ticks:
		w.step()
		out.append_array(H.events_of(w, type))
	return out


func _first_tick(w: World, type: String, limit: int) -> int:
	for i in limit:
		w.step()
		if not H.events_of(w, type).is_empty():
			return w.tick - 1
	return -1


func test_rules_load() -> void:
	var r: Dictionary = _real().raid_rules
	check(not r.is_empty(), "raid rules loaded")
	check_eq(int(r["first_raid"]), 210, "first raid at 3.5 minutes")
	check(r["waves"].size() >= 15, "a wave table")


func test_off_by_default_and_when_set_off() -> void:
	var w := World.new(_real(), 1, 2)
	w.spawn_building("ant_hive", 0, H.at(20, 20))
	w.spawn_building("neutral_wasp_nest", -1, H.at(60, 20))
	check(not w.neutral.raids.enabled(), "no map, no raids (bare test worlds stay quiet)")
	check(_events(w, "raid_warning", 5 * MINUTE).is_empty(), "no raid in five minutes")


func test_first_raid_schedule_warning_and_direction() -> void:
	var w := _world()
	w.spawn_building("neutral_wasp_nest", -1, H.at(70, 20))
	var warn_tick := _first_tick(w, "raid_warning", 5 * MINUTE)
	check_eq(warn_tick, (210 - 18) * TPS, "warned 18 s before the 3.5 min raid")
	var ev: Dictionary = w.neutral.raids.pending(0)
	check_eq(ev.get("direction"), "east", "the nest is east of player 0")
	check_eq(ev.get("text"), "Wasp raid incoming from the east", "notice text")
	check_eq(ev.get("eta_ticks"), 18 * TPS, "eta in the warning")
	var launch := H.step_until(w, "raid_launched", 20 * TPS)
	check_eq(w.tick - 1, 210 * TPS, "launched at 3.5 min")
	check_eq(launch.get("player"), 0, "player 0 first")
	var raider := w.get_entity(int(launch["units"][0]))
	check(w.neutral.is_raider(raider), "raiders are flagged for the UI and bots")
	check_eq(raider.order, Entity.Order.ATTACK_MOVE, "and attack-move")
	check_eq(raider.target_pos, H.at(20, 20), "on the base")


func test_every_player_is_raided() -> void:
	var w := _world()
	w.spawn_building("neutral_wasp_nest", -1, H.at(64, 64))
	var launched := _events(w, "raid_launched", 4 * MINUTE)
	var players := {}
	for ev in launched:
		players[ev["player"]] = true
	check_eq(players.size(), 2, "both players get a raid")


func test_raids_escalate_with_time_and_bosses_come() -> void:
	var w := _world()
	w.spawn_building("neutral_hornet_hive", -1, H.at(70, 20))
	var early := H.step_until(w, "raid_warning", 5 * MINUTE)
	var late_w := _world()
	late_w.spawn_building("neutral_hornet_hive", -1, H.at(70, 20))
	late_w.tick = 14 * MINUTE
	var late := H.step_until(late_w, "raid_warning", 5 * MINUTE)
	check(int(late["level"]) > int(early["level"]), "later raids are higher level (%d > %d)" % [late["level"], early["level"]])
	check_eq(late.get("kind"), "boss", "a boss wave once one is due")
	var n_early := 0
	for u: Dictionary in early["units"]:
		n_early += int(u["count"])
	check(n_early >= 2 and n_early <= 4, "first raid is small (%d units)" % n_early)


func test_more_living_nests_mean_stronger_raids() -> void:
	var w := _world()
	w.spawn_building("neutral_wasp_nest", -1, H.at(70, 20))
	var one := H.step_until(w, "raid_warning", 5 * MINUTE)
	var many := _world()
	for i in 12:
		many.spawn_building("neutral_wasp_nest", -1, H.at(70 + (i % 4) * 6, 40 + (i / 4) * 6))
	many.spawn_building("neutral_wasp_nest", -1, H.at(70, 20))
	var ev := H.step_until(many, "raid_warning", 5 * MINUTE)
	check_eq(int(ev["level"]), int(one["level"]) + 2, "12 nests add the capped +2")


func test_expansions_are_raided_first_then_raiders_retarget() -> void:
	var w := _world()
	var exp := w.spawn_building("ant_hive", 0, H.at(50, 50))
	w.spawn_building("neutral_wasp_nest", -1, H.at(90, 50))
	check_eq(w.neutral.raids.target_for(0), exp, "the expansion, not the main")
	var ev := H.step_until(w, "raid_launched", 5 * MINUTE)
	while int(ev.get("player", -1)) != 0:
		ev = H.step_until(w, "raid_launched", MINUTE)
	check_eq(ev.get("target"), exp.id, "the raid goes for it")
	w._kill(exp, -1)
	w.run(RAIDS_RETARGET + 2)
	var r := w.get_entity(int(ev["units"][0]))
	check_eq(r.target_pos, H.at(20, 20), "with the expansion gone, on to the main")


const RAIDS_RETARGET := Raids.RETARGET_TICKS


func test_destroying_the_nest_cancels_and_stops_its_raids() -> void:
	var w := _world()
	var nest := w.spawn_building("neutral_wasp_nest", -1, H.at(70, 20))
	H.step_until(w, "raid_warning", 5 * MINUTE)
	w._kill(nest, -1)
	var ev := H.step_until(w, "raid_cancelled", 20 * TPS)
	check_eq(ev.get("reason"), "nest destroyed", "pending raid cancelled")
	# Nest waves need their nest; nest-free hazards only start at minute 6.
	check(_events(w, "raid_launched", MINUTE).is_empty(), "no more raids from it")


func test_pressure_scales_timing_and_size() -> void:
	var low := _world("low")
	low.spawn_building("neutral_wasp_nest", -1, H.at(70, 20))
	var brutal := _world("brutal")
	brutal.spawn_building("neutral_wasp_nest", -1, H.at(70, 20))
	var lt := _first_tick(low, "raid_warning", 10 * MINUTE)
	var bt := _first_tick(brutal, "raid_warning", 10 * MINUTE)
	check(bt < lt, "brutal raids come first (%d < %d)" % [bt, lt])
	var sizes := []
	for w: World in [low, brutal]:
		var n := 0
		for u: Dictionary in w.neutral.raids.pending(0).get("units", []):
			n += int(u["count"])
		sizes.append(n)
	check(sizes[1] > sizes[0], "brutal waves are bigger (%s)" % [sizes])
	var off := _world("off")
	off.spawn_building("neutral_wasp_nest", -1, H.at(70, 20))
	check(_events(off, "raid_warning", 6 * MINUTE).is_empty(), "off means off")


func test_killing_raiders_pays_bounty_and_xp() -> void:
	var w := _world()
	w.spawn_building("neutral_wasp_nest", -1, H.at(40, 20))
	var hero := w.spawn_unit("hero_queen_ant", 0, H.at(24, 20))
	var ev := H.step_until(w, "raid_launched", 5 * MINUTE)
	while int(ev.get("player", -1)) != 0:
		ev = H.step_until(w, "raid_launched", MINUTE)
	var r := w.get_entity(int(ev["units"][0]))
	r.hp = 1
	w.issue(Command.attack(w.tick, 0, [hero.id] as Array[int], r.id))
	var b := H.step_until(w, "bounty", 30 * TPS)
	check_eq(b.get("player"), 0, "defending pays")
	check(w.heroes.record_of(hero).xp > 0, "and gives hero XP")


func test_kamikaze_raiders_blow_up_on_contact() -> void:
	var w := _world("normal", 1, _only_waves(["bombardier_swarm"]))
	w.spawn_building("neutral_ant_mound", -1, H.at(45, 20))
	var guard := w.spawn_unit("ant_soldier", 0, H.at(30, 20))
	guard.speed = 0
	var ev := H.step_until(w, "kamikaze", 6 * MINUTE)
	check(not ev.is_empty(), "a bombardier reached the line and blew up")
	check(guard.hp < w.max_hp(guard) or not guard.alive, "the blast hurt the guard")


func test_foot_stomp_hazard_lands_on_the_target_after_the_warning() -> void:
	var w := _world("normal", 1, _only_waves(["foot_stomp"]))
	var worker := w.spawn_unit("ant_worker", 0, H.at(22, 20))
	var warn := H.step_until(w, "raid_warning", 5 * MINUTE)
	check_eq(warn.get("kind"), "hazard", "hazard warning")
	check_eq(warn.get("from"), H.at(20, 20), "lands on the target")
	var burst := H.step_until(w, "death_burst", 21 * TPS)
	check_eq(burst.get("ability"), "hazard_stomp_impact", "the foot comes down")
	check(not worker.alive, "a worker that did not move is squashed")


func test_raids_are_deterministic() -> void:
	var hashes: Array[int] = []
	for i in 2:
		var w := _world("high", 42)
		w.spawn_building("neutral_wasp_nest", -1, H.at(64, 30))
		w.spawn_building("neutral_spider_egg_sacs", -1, H.at(80, 80))
		for k in 3:
			w.spawn_unit("ant_soldier", 0, H.at(24, 22 + k))
		w.run(9 * MINUTE)
		hashes.append(w.state_hash())
	check_eq(hashes[0], hashes[1], "same seed, same raids")
	var other := _world("high", 43)
	other.spawn_building("neutral_wasp_nest", -1, H.at(64, 30))
	other.spawn_building("neutral_spider_egg_sacs", -1, H.at(80, 80))
	for k in 3:
		other.spawn_unit("ant_soldier", 0, H.at(24, 22 + k))
	other.run(9 * MINUTE)
	check(other.state_hash() != hashes[0], "the schedule is seeded")


## Tuning target: the first raid falls to the start (hive, 5 workers) plus two soldiers.
func test_first_raid_is_defendable_with_starting_units_and_two_soldiers() -> void:
	var w := _world()
	w.spawn_building("neutral_wasp_nest", -1, H.at(60, 20))
	var hive: Entity = w.entities()[0]
	var defenders: Array[int] = []
	for k in 5:
		defenders.append(w.spawn_unit("ant_worker", 0, H.at(18 + k, 24)).id)
	for k in 2:
		defenders.append(w.spawn_unit("ant_soldier", 0, H.at(22, 22 + k)).id)
	var ev := H.step_until(w, "raid_launched", 5 * MINUTE)
	while int(ev.get("player", -1)) != 0:
		ev = H.step_until(w, "raid_launched", MINUTE)
	var raid_id: int = ev["raid"]
	var defeated := false
	for t in 90 * TPS:
		w.step()
		for d in H.events_of(w, "raid_defeated"):
			defeated = defeated or d["raid"] == raid_id
		if defeated:
			break
	check(defeated, "the first raid is beaten")
	check(hive.alive and hive.hp > w.max_hp(hive) / 2 if hive.is_unit() else hive.alive, "the hive stands")


func test_roaming_camp_patrols_and_hunts_stragglers() -> void:
	var w := World.new(_real(), 1, 2)
	w.neutral.add_camp({"id": 300, "x": 20.0, "y": 20.0, "guard_radius": 6.0, "hunt": true,
		"patrol": [{"x": 60.0, "y": 20.0}]})
	var m := w.spawn_unit("creep_mantis_nymph", -1, H.at(20, 20))
	w.neutral.add_creep(m, 300)
	w.run(5 * TPS)
	check(m.position.x > H.at(25, 0).x, "the hunter walks its route (x = %d)" % m.position.x)
	# A group in its path is left alone; a lone worker is hunted.
	var c: Vector2i = w.neutral._camps[300].center
	var a := w.spawn_unit("ant_soldier", 0, c + H.at(4, 3))
	w.spawn_unit("ant_soldier", 0, c + H.at(5, 3))
	a.speed = 0
	w.run(SCAN)
	check_eq(w.neutral.creep_state(m), Neutral.State.IDLE, "a pair is not prey")
	var w2 := World.new(_real(), 1, 2)
	w2.neutral.add_camp({"id": 300, "x": 20.0, "y": 20.0, "guard_radius": 6.0, "hunt": true, "patrol": [{"x": 60.0, "y": 20.0}]})
	var m2 := w2.spawn_unit("creep_mantis_nymph", -1, H.at(20, 20))
	w2.neutral.add_creep(m2, 300)
	var lone := w2.spawn_unit("ant_worker", 0, H.at(24, 22))
	lone.speed = 0
	var ev := H.step_until(w2, "camp_aggro", 2 * SCAN)
	check_eq(ev.get("target"), lone.id, "a lone worker far from home is")


const SCAN := Neutral.SCAN_TICKS * 2


func test_nocturnal_creeps_see_further_at_night() -> void:
	for night in [0, 1]:
		var w := World.new(_real(), 1, 2)
		w.neutral.night_override = night
		w.neutral.add_camp({"id": 301, "x": 20.0, "y": 20.0, "guard_radius": 6.0})
		w.neutral.add_creep(w.spawn_unit("creep_earwig", -1, H.at(20, 20)), 301)
		var u := w.spawn_unit("ant_soldier", 0, H.at(28, 20))
		u.speed = 0
		var ev := H.step_until(w, "camp_aggro", SCAN)
		check_eq(not ev.is_empty(), night == 1, "8 away: aggro only at night (night=%d)" % night)
