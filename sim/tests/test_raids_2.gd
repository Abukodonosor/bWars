## Neutral raids and roaming hunters, part 2: pressure, bounties, kamikazes,
## hazards, determinism, defendability, roaming camps and night sight.
extends "test_raids_base.gd"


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
