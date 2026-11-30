## Creep camps (aggro, leash, sleep), bounties and hero XP on the real neutral
## data (sim/neutral.gd, docs/NEUTRALS.md). Drops, respawn, mercenary camps and
## determinism are in test_neutral_2.gd.
extends "test_neutral_base.gd"


func test_neutral_data_loads() -> void:
	var d = _real()
	var sizes := {}
	for u: Variant in d.units.values():
		if not u.creep_size.is_empty():
			sizes[u.creep_size] = int(sizes.get(u.creep_size, 0)) + 1
	for s in ["tiny", "small", "medium", "large", "huge"]:
		check(int(sizes.get(s, 0)) >= 3, "at least three %s creeps: %s" % [s, sizes])
	check_eq(d.units["creep_rhino_ancient"].level, 10, "boss level")
	check_eq(d.units["creep_aphid"].sleeps_at, "night", "aphids sleep at night")
	check(d.units["creep_wasp"].creep_bounty.get("food", 0) > 0, "bounty loaded")
	check(d.buildings["neutral_wasp_merc_nest"].is_mercenary(), "merc camp loaded")


func test_idle_camp_ignores_units_outside_guard_radius() -> void:
	var w := _world()
	var creeps := _camp(w, ["creep_aphid", "creep_aphid"])
	var scout := w.spawn_unit("ant_worker", 0, H.at(30, 20))
	w.run(40)
	check_eq(w.neutral.creep_state(creeps[0]), Neutral.State.IDLE, "calm while the scout stays 10 away")
	check_eq(creeps[0].position, H.at(20, 20), "creep stays home")
	check(scout.hp == w.max_hp(scout), "scout untouched")


func test_entering_guard_radius_aggroes_the_whole_camp() -> void:
	var w := _world()
	var creeps := _camp(w, ["creep_aphid", "creep_aphid", "creep_ladybug"])
	var scout := w.spawn_unit("ant_worker", 0, H.at(32, 20))
	w.issue(Command.move(0, 0, _ids([scout]), H.at(24, 20)))
	var ev := _saw(w, "camp_aggro", 200)
	check_eq(ev.get("camp"), CAMP, "camp aggroes")
	check_eq(ev.get("target"), scout.id, "on the intruder")
	for c in creeps:
		check_eq(w.neutral.creep_state(c), Neutral.State.FIGHT, "every member fights (group aggro)")


func test_hitting_one_creep_pulls_its_camp_and_linked_camps() -> void:
	var w := _world()
	var creeps := _camp(w, ["creep_aphid", "creep_aphid"], {"guard_radius": 3.0})
	w.neutral.add_camp({"id": 101, "x": 26.0, "y": 20.0, "guard_radius": 3.0})
	var neighbour := w.spawn_unit("creep_gnat", -1, H.at(26, 20))
	w.neutral.add_creep(neighbour, 101)
	# A ranged ant well outside both guard radii shoots one aphid.
	var shooter := w.spawn_unit("ant_spitter", 0, H.at(20, 15))
	shooter.speed = 0
	w.issue(Command.attack(0, 0, _ids([shooter]), creeps[0].id))
	_saw(w, "damaged", 200)
	w.run(2)
	check_eq(w.neutral.creep_state(creeps[1]), Neutral.State.FIGHT, "camp-mate joins")
	check_eq(w.neutral.creep_state(neighbour), Neutral.State.FIGHT, "camp within the call radius joins")


func test_spell_damage_aggroes_the_camp() -> void:
	var w := _world()
	var creeps := _camp(w, ["creep_aphid", "creep_aphid"], {"guard_radius": 2.0})
	# Far away (out of everyone's sight): only the spell's event can wake them.
	var caster := w.spawn_unit("ant_spitter", 0, H.at(20, 60))
	w.abilities.deal_damage(caster, creeps[0], 5, "test")
	w.neutral.tick()
	check_eq(w.neutral.creep_state(creeps[1]), Neutral.State.FIGHT, "spell damage counts as a hit")


func test_leash_return_and_heal() -> void:
	var w := _world()
	var creeps := _camp(w, ["creep_ladybug"], {"leash_radius": 10.0})
	var bug := creeps[0]
	var runner := w.spawn_unit("yellow_runner", 0, H.at(24, 20))
	_saw(w, "camp_aggro", 20)
	bug.hp = 100
	# Kite away east, far past the leash.
	w.issue(Command.move(w.tick, 0, _ids([runner]), H.at(70, 20)))
	var ev := _saw(w, "creep_returning", 400)
	check_eq(ev.get("id"), bug.id, "gives up at the leash")
	check(Fixed.dist(bug.position, H.at(20, 20)) <= Fixed.from_float(10.5), "turned around near the leash edge")
	ev = _saw(w, "creep_home", 400)
	check_eq(ev.get("id"), bug.id, "walks home")
	check_eq(bug.hp, w.max_hp(bug), "full HP at home")
	check_eq(bug.position, H.at(20, 20), "back on its spot")
	w.run(SCAN_SETTLE)
	check(w.neutral.camps()[0]["fighting"] == false, "camp calms down")


const SCAN_SETTLE := 10


func test_returning_creeps_ignore_hits() -> void:
	var w := _world()
	var creeps := _camp(w, ["creep_ladybug"], {"guard_radius": 3.0, "leash_radius": 12.0})
	var runner := w.spawn_unit("yellow_runner", 0, H.at(22.5, 20))
	_saw(w, "camp_aggro", 20)
	w.issue(Command.move(w.tick, 0, _ids([runner]), H.at(60, 20)))
	_saw(w, "creep_returning", 400)
	# Shoot it on the way home from outside the guard radius.
	var shooter := w.spawn_unit("ant_spitter", 0, creeps[0].position + H.at(0, 4))
	shooter.speed = 0
	w.issue(Command.attack(w.tick, 0, _ids([shooter]), creeps[0].id))
	var hit_while_returning := false
	for t in 60:
		var returning := w.neutral.creep_state(creeps[0]) == Neutral.State.RETURN
		w.step()
		for ev in H.events_of(w, "damaged") + H.events_of(w, "ability_damage"):
			hit_while_returning = hit_while_returning or (returning and ev["id"] == creeps[0].id)
		if returning:
			check(H.events_of(w, "camp_aggro").is_empty(), "no aggro while returning")
			check(w.neutral.creep_state(creeps[0]) != Neutral.State.FIGHT, "keeps walking home while shot")
	check(hit_while_returning, "the shot landed during the return")


func test_sleeping_camp_wakes_only_when_hit() -> void:
	var w := _world()
	w.neutral.night_override = 1
	var creeps := _camp(w, ["creep_aphid", "creep_aphid"])
	check(w.neutral.is_asleep(creeps[0]), "aphids sleep at night")
	var scout := w.spawn_unit("ant_soldier", 0, H.at(23, 20))
	scout.speed = 0
	w.run(30)
	check_eq(w.neutral.creep_state(creeps[0]), Neutral.State.IDLE, "a unit next to sleepers does not wake them")
	w.issue(Command.attack(w.tick, 0, _ids([scout]), creeps[0].id))
	_saw(w, "camp_aggro", 60)
	check(not w.neutral.is_asleep(creeps[1]), "the hit wakes the camp")
	check_eq(w.neutral.creep_state(creeps[1]), Neutral.State.FIGHT, "and it fights")
	w.neutral.night_override = 0
	var w2 := _world()
	var day := _camp(w2, ["creep_aphid"])
	w2.neutral.night_override = 0
	check(not w2.neutral.is_asleep(day[0]), "awake by day")


func test_kill_pays_bounty_and_hero_xp() -> void:
	var w := _world()
	var creeps := _camp(w, ["creep_wasp"])
	var hero := w.spawn_unit("hero_queen_ant", 0, H.at(24, 20))
	var food: int = w.players[0]["food"]
	var minerals: int = w.players[0]["minerals"]
	creeps[0].hp = 1
	w.issue(Command.attack(0, 0, _ids([hero]), creeps[0].id))
	var ev := _saw(w, "bounty", 200)
	var bounty: Dictionary = _real().units["creep_wasp"].creep_bounty
	check_eq(ev.get("player"), 0, "bounty to the killer's owner")
	check_eq(w.players[0]["food"], food + bounty["food"], "food bounty")
	check_eq(w.players[0]["minerals"], minerals + bounty["minerals"], "minerals bounty")
	# Existing XP rules: creep xp (85) x creep_percent 120%, level 1 hero vs level 4 creep = no falloff.
	check_eq(w.heroes.record_of(hero).xp, 85 * 120 / 100, "hero XP from the creep's xp field")
	check_eq(w.neutral.camps()[0]["alive"], 0, "camp cleared")


func test_xp_falls_off_for_high_level_heroes() -> void:
	var w := _world()
	var creeps := _camp(w, ["creep_aphid"])
	var hero := w.spawn_unit("hero_queen_ant", 0, H.at(23, 20))
	var r = w.heroes.record_of(hero)
	w.heroes.add_xp(hero, 2000)   # level 6
	var before: int = r.xp
	creeps[0].hp = 1
	w.issue(Command.attack(w.tick, 0, _ids([hero]), creeps[0].id))
	_saw(w, "bounty", 200)
	# Level 6 hero vs level 1 creep: 100 - 5 x 10 = 50%.
	check_eq(r.xp - before, 25 * 120 / 100 * 50 / 100, "falloff applies to creeps")


## Loot is sim/loot.gd's (docs/LOOT.md): a player clearing a camp rolls its
## camp:<difficulty> table at the camp centre, on the seeded rng.
