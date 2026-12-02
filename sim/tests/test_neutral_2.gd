## Creep camps, part 2: camp drops, respawn, mercenary camps, determinism and
## shipped maps (sim/neutral.gd, docs/NEUTRALS.md).
extends "test_neutral_base.gd"


func test_cleared_camp_rolls_camp_loot_seeded() -> void:
	var drops: Array = []
	for i in 2:
		var w := H.with_rules(_world(77), {"loot": true})
		var creeps := _camp(w, ["creep_aphid", "creep_aphid"])
		var hero := w.spawn_unit("hero_queen_ant", 0, H.at(23, 20))
		for c in creeps:
			c.hp = 1
			w.issue(Command.attack(0, 0, _ids([hero]), c.id, true))
		var types: Array[String] = []
		for t in 600:
			w.step()
			for ev in H.events_of(w, "pickup_dropped"):
				if ev.get("source") == "camp":
					types.append(ev["pickup_type"])
			if not H.events_of(w, "camp_cleared").is_empty():
				break
		drops.append(types)
	check(not drops[0].is_empty(), "the cleared camp drops loot")
	check_eq(drops[0], drops[1], "same seed, same loot")


func test_camp_respawns_after_timer() -> void:
	var w := _world()
	var creeps := _camp(w, ["creep_aphid", "creep_gnat"], {"respawn": 5.0})
	var hero := w.spawn_unit("hero_queen_ant", 0, H.at(23, 20))
	for c in creeps:
		c.hp = 1
	w.issue(Command.attack(0, 0, _ids([hero]), creeps[0].id))
	w.issue(Command.attack(0, 0, _ids([hero]), creeps[1].id, true))
	var ev := _saw(w, "camp_cleared", 400)
	check_eq(ev.get("respawn_ticks"), 5 * TPS, "respawn timer starts")
	# Hero walks off so the respawn is not blocked.
	w.issue(Command.move(w.tick, 0, _ids([hero]), H.at(60, 20)))
	ev = _saw(w, "camp_respawned", 8 * TPS)
	check(not ev.is_empty(), "camp came back")
	check_eq(w.count_units(-1, "creep_aphid"), 1, "aphid back")
	check_eq(w.count_units(-1, "creep_gnat"), 1, "gnat back")
	var back := w.get_entity(int(ev["units"][0]))
	check_eq(back.position, H.at(20, 20), "at its original spot")
	check_eq(w.neutral.camp_of(back), CAMP, "in its camp")


func test_respawn_waits_for_players_to_leave() -> void:
	var w := _world()
	var creeps := _camp(w, ["creep_aphid"], {"respawn": 2.0})
	var hero := w.spawn_unit("hero_queen_ant", 0, H.at(23, 20))
	creeps[0].hp = 1
	w.issue(Command.attack(0, 0, _ids([hero]), creeps[0].id))
	_saw(w, "camp_cleared", 200)
	w.run(4 * TPS)
	check_eq(w.count_units(-1, "creep_aphid"), 0, "hero standing in the camp blocks the respawn")


func test_camp_without_respawn_stays_empty() -> void:
	var w := _world()
	var creeps := _camp(w, ["creep_aphid"])
	var hero := w.spawn_unit("hero_queen_ant", 0, H.at(23, 20))
	creeps[0].hp = 1
	w.issue(Command.attack(0, 0, _ids([hero]), creeps[0].id))
	_saw(w, "camp_cleared", 200)
	w.issue(Command.move(w.tick, 0, _ids([hero]), H.at(60, 20)))
	w.run(120 * TPS / 10)
	check_eq(w.count_units(-1, "creep_aphid"), 0, "no respawn by default")


func _merc_world() -> Array:
	var w := _world()
	w.spawn_building("ant_hive", 0, H.at(0, 0))
	var nest := w.spawn_building("neutral_wasp_merc_nest", -1, H.at(30, 30))
	return [w, nest]


func test_merc_hire_pays_spawns_and_uses_stock() -> void:
	var setup := _merc_world()
	var w: World = setup[0]
	var nest: Entity = setup[1]
	var near := w.spawn_unit("ant_worker", 0, H.at(30, 36))
	var food: int = w.players[0]["food"]
	w.issue(Command.train(0, 0, nest.id, "creep_hornet"))
	var ev := _saw(w, "hired", 2)
	check_eq(ev.get("unit"), "creep_hornet", "hired")
	var merc := w.get_entity(int(ev["id"]))
	check_eq(merc.owner, 0, "owned by the hiring player")
	check(not w.neutral.is_creep(merc), "a hired unit is not a camp creep")
	check_eq(w.players[0]["food"], food - 160, "paid the offer's cost")
	check_eq(w.neutral.merc_offers(nest)[2]["stock"], 0, "stock used")
	w.issue(Command.train(w.tick, 0, nest.id, "creep_hornet"))
	ev = _saw(w, "rejected", 2)
	check_eq(ev.get("reason"), "out of stock", "only one hornet in stock")
	ev = _saw(w, "merc_restocked", 95 * TPS)
	check_eq(ev.get("unit"), "creep_hornet", "restocks after 90 s")
	check_eq(w.neutral.merc_offers(nest)[2]["stock"], 1, "back in stock")
	check(near != null, "keeps the scout")


func test_merc_hire_needs_a_unit_nearby() -> void:
	var setup := _merc_world()
	var w: World = setup[0]
	var nest: Entity = setup[1]
	w.spawn_unit("ant_worker", 0, H.at(2, 6))
	w.issue(Command.train(0, 0, nest.id, "creep_wasp"))
	var ev := _saw(w, "rejected", 2)
	check_eq(ev.get("reason"), "bring a unit closer to hire", "too far")
	w.issue(Command.train(w.tick, 0, nest.id, "ant_worker"))
	ev = _saw(w, "rejected", 2)
	check(str(ev.get("reason")).begins_with("this camp does not offer"), "only listed offers")


func test_creep_fight_is_deterministic() -> void:
	var hashes: Array[int] = []
	for i in 2:
		var w := _world(5)
		_camp(w, ["creep_hornet", "creep_wasp", "creep_wasp"], {"respawn": 3.0})
		var hero := w.spawn_unit("hero_queen_ant", 0, H.at(40, 20))
		var army: Array[Entity] = [hero]
		for k in 4:
			army.append(w.spawn_unit("ant_soldier", 0, H.at(40, 22 + k)))
		w.issue(Command.attack_move(10, 0, _ids(army), H.at(20, 20)))
		w.run(60 * TPS)
		hashes.append(w.state_hash())
	check_eq(hashes[0], hashes[1], "same seed and commands, same hash")


func test_shipped_maps_register_camps() -> void:
	var maps_dir := ProjectSettings.globalize_path("res://").path_join("../maps").simplify_path()
	var starts := MapSetup.read_faction_starts(DataLoader.default_data_dir())
	for f in DirAccess.get_files_at(maps_dir):
		if f.get_extension() != "json":
			continue
		var m: MapData = MapData.load_file(maps_dir.path_join(f))
		var w := World.new(_real(), 1, m.players)
		MapSetup.populate(w, m, {0: "ants", 1: "spiders"}, starts)
		check_eq(w.neutral.camps().size(), m.creep_camps.size(), "%s: every camp registered" % f)
		var members := 0
		for c in w.neutral.camps():
			members += int(c["alive"])
		var in_camps := 0
		for u in m.units:
			if u.has("camp"):
				in_camps += 1
		check_eq(members, in_camps, "%s: every creep in its camp" % f)
