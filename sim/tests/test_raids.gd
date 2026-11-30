## Neutral raids (sim/raids.gd, sim/neutral.gd; docs/NEUTRALS.md, Raids and
## pressure): schedule, targets, escalation, retargeting, nest loss. The rest
## is in test_raids_2.gd.
extends "test_raids_base.gd"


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
