## Evolution, part 2: elements (matrix, hybrid, extinguish), the tree API,
## experience gates, the rank ladder and the determinism hash.
## Fixtures: sim/tests/fixtures_evolution over fixtures/.
extends "test_evolution_base.gd"


func test_element_matrix_and_hybrid() -> void:
	var w := H.evolution_world()
	var water := _soldier(w, 0, 20)
	var fire := _soldier(w, 2, 20, 1)
	var plain := _soldier(w, 4, 20, 1)
	water.evolution = _record({"water": 1})
	fire.evolution = _record({"fire": 1})
	var ad = w.data.units["ant_soldier"]
	var base: int = w.combat.damage_for(ad, plain, water)
	var vs_fire: int = w.combat.damage_for(ad, fire, water)
	check(vs_fire > base, "water hits fire harder")
	check_eq(w.evolution.damage_percent(water, fire, "bite"), 140, "water -> fire 140%")
	check_eq(w.evolution.damage_percent(fire, water, "bite"), 70, "fire -> water 70%")
	var steam := _soldier(w, 6, 20, 1)
	steam.evolution = _record({"fire": 1, "water": 1})
	check_eq(w.evolution.damage_percent(water, steam, "bite"), 100, "steam takes neutral from water")
	check_eq(w.evolution.damage_percent(fire, steam, "bite"), 100, "steam takes neutral from fire")
	check_eq(w.evolution.combo_of(steam).name, "Steam", "hybrid found")
	var metal := _soldier(w, 8, 20, 1)
	metal.evolution = _record({"metal": 1})
	check_eq(w.evolution.damage_percent(plain, metal, "bite"), 80, "metal resists bite")


func test_water_hit_extinguishes_fire() -> void:
	var w := H.evolution_world()
	var water := _soldier(w, 0, 20)
	var fire := _soldier(w, 1, 20, 1)
	w.evolution.attach(water, _record({"water": 1}))
	w.evolution.attach(fire, _record({"fire": 1}))
	# Another fire unit set it burning (its own burn ability, data dot).
	w.abilities.apply_from(fire, "evo_fx_burn", water)
	check(water.ability_state.has_buff_type("dot"), "water unit burning")
	w.abilities.apply_from(water, "evo_fx_burn", fire)
	check(fire.ability_state.has_buff_type("dot"), "fire unit burning")
	var ad = w.data.units["ant_soldier"]
	w.combat._damage(water.id, ad, fire, false)
	check(not fire.ability_state.has_buff_type("dot"), "the water hit put the burn out")
	check(not _ev(w, "element_hook").is_empty(), "steam burst event")
	check(w.abilities.cooldown_left(fire, "evo_fx_flare") >= 3 * Fixed.TICK_RATE - 1, "fire abilities locked")
	w.combat._damage(fire.id, ad, water, false)
	check(water.ability_state.has_buff_type("dot"), "fire does not cleanse water")


func test_tree_api() -> void:
	var w := H.evolution_world()
	var tree := EvolutionTree.new(w.data)
	check_eq(tree.roots("ants"), ["ant_worker"] as Array[String], "roots")
	var kids := tree.children("ant_soldier").map(func(e: Dictionary) -> String: return e["to"])
	kids.sort()
	check_eq(kids, ["evo_major", "evo_stalker", "evo_titan", "evo_veteran"], "children of the soldier (veteran: rank ladder)")
	check_eq(tree.parents("evo_titan").size(), 2, "two ways to the titan")
	var pc := tree.path_cost("ant_worker", "evo_titan")
	check_eq(pc.get("steps"), 2, "shortest chain")
	check_eq(pc.get("path"), ["ant_worker_to_soldier", "evo_soldier_to_titan_by_hero"], "cheapest of the shortest")
	check(tree.path_cost("evo_titan", "ant_worker").is_empty(), "no way back")
	var avail := tree.available_mutations("ant_soldier", ["evo_caste_chamber"])
	check_eq(avail.size(), 1, "only the chamber's mutation")
	var lay := tree.layout("ants")
	check_eq(lay, tree.layout("ants"), "layout is deterministic")
	check_eq(lay["nodes"]["evo_titan"]["row"], 3, "titan on the third mutation row (longest path)")
	check_eq(lay["super"].get("id"), "super_fx", "super node")
	check_eq(tree.problems("ants"), [] as Array[String], "fixture tree is valid")
	var g := tree.gains_by_path(["infuse_chitin_forge", "infuse_evo_caste_chamber"], {"evo_caste_chamber": "water"})
	check_eq(g["aspects"], {"metal": 1, "water": 1}, "gains by path")


func test_experience_counts_hits_damage_kills_battles() -> void:
	var w := H.evolution_world()
	var s := _soldier(w, 20, 20)
	var foe := w.spawn_unit("ant_worker", 1, H.at(21, 20))
	foe.hp = 20
	w.issue(Command.attack(0, 0, [s.id] as Array[int], foe.id))
	w.run(200)
	check(foe.alive == false or w.get_entity(foe.id) == null, "worker killed")
	var xp = s.evo_xp
	check(xp.hits >= 2, "hits counted")
	check(xp.damage_dealt >= 20, "damage dealt counted")
	check_eq(xp.kills, 1, "kill counted")
	check_eq(xp.battles, 1, "one battle")
	check_eq(xp.value("time_alive", w.tick), w.tick, "alive since spawn")
	var other := _soldier(w, 40, 20)
	# A soldier (the fixture worker has no attack, so its hits deal 0), out of
	# sight so the two do not keep fighting through the quiet spell.
	var foe2 := w.spawn_unit("ant_soldier", 1, H.at(140, 20))
	# Injected between ticks: count it as World.step counts its own events
	# (step() clears w.events first, so it would never see this hit).
	w.combat._damage(foe2.id, w.data.units["ant_soldier"], other, false)
	w.evolution.count(w.events)
	check(other.evo_xp.damage_taken > 0, "damage taken counted")
	w.step()
	w.run(6 * Fixed.TICK_RATE)
	w.combat._damage(foe2.id, w.data.units["ant_soldier"], other, false)
	w.evolution.count(w.events)
	check_eq(other.evo_xp.battles, 2, "a hit after a quiet spell is a new battle")


func test_experience_gates_and_is_partly_consumed() -> void:
	var w := H.evolution_world()
	var s := _soldier(w)
	var forge := H.first_id(w, 0, "chitin_forge")
	w.issue(Command.mutate(0, 0, s.id, forge, "evo_soldier_to_veteran"))
	w.step()
	check_eq(String(_ev(w, "rejected").get("reason", "")), "Needs experience: Hits 0/3, Kills 0/1", "locked by experience")
	var rows: Array = w.evolution.experience_progress(s, w.data.mutations["evo_soldier_to_veteran"])
	check_eq(rows.size(), 2, "two progress rows")
	check(not w.evolution.ready_steps(s).has("evo_soldier_to_veteran"), "not ready yet")
	s.evo_xp.hits = 4
	s.evo_xp.kills = 1
	check(w.evolution.ready_steps(s).has("evo_soldier_to_veteran"), "ready to evolve")
	var vet := _evolve(w, s.id, "chitin_forge", "evo_soldier_to_veteran")
	check(vet != null and vet.type_id == "evo_veteran", "veteran")
	if vet != null:
		check_eq(vet.evo_xp.hits, 2, "consume_pct 50 leaves half the hits")
		check_eq(vet.evo_xp.kills, 0, "half a kill rounds down")


func test_same_building_rank_ladder() -> void:
	var w := H.evolution_world()
	var rookie := _soldier(w)
	rookie.evo_xp.hits = 3
	rookie.evo_xp.kills = 1
	var vet := _evolve(w, rookie.id, "chitin_forge", "evo_soldier_to_veteran")
	var forge := H.first_id(w, 0, "chitin_forge")
	w.issue(Command.mutate(0, 0, vet.id, forge, "evo_veteran_to_elite"))
	w.step()
	check_eq(String(_ev(w, "rejected").get("reason", "")), "Needs experience: Hits 1/6", "rank II needs fresh experience")
	vet.evo_xp.hits = 6
	var elite := _evolve(w, vet.id, "chitin_forge", "evo_veteran_to_elite")
	check(elite != null and elite.type_id == "evo_elite", "rank II in the same building")
	if elite != null:
		check_eq(elite.evolution.visited, ["chitin_forge"] as Array[String], "one building, two visits")
		check_eq(elite.evolution.rank_of("t_plating"), 2, "the revisit ranked the forge trait up")
	# Infusion ranks cost more each time: plating rank 2 costs twice rank 1.
	var s := _soldier(w, 2, 4)
	var food: int = w.players[0]["food"]
	_evolve(w, s.id, "chitin_forge", "infuse_chitin_forge")
	var first: int = food - w.players[0]["food"]
	food = w.players[0]["food"]
	_evolve(w, s.id, "chitin_forge", "infuse_chitin_forge")
	check_eq(food - w.players[0]["food"], first * 2, "rank 2 costs double")


func test_rows_for_is_the_shared_layout() -> void:
	var lay := EvolutionTree.rows_for(["w"], [{"from": "w", "to": "b"}, {"from": "w", "to": "a"}, {"from": "a", "to": "c"},
		{"from": "b", "to": "c"}])
	check_eq(lay["rows"], [["w"], ["a", "b"], ["c"]], "rows by longest depth, ids sorted")
	check_eq(lay["nodes"]["c"], {"row": 2, "col": 0}, "c under its parents")
	var cyc := EvolutionTree.rows_for(["x"], [{"from": "x", "to": "y"}, {"from": "y", "to": "x"}])
	check(cyc["rows"].size() <= EvolutionTree.MAX_DEPTH * 2 + 1, "a cycle stays bounded")


func test_determinism_hash() -> void:
	var a := _scripted_game()
	var b := _scripted_game()
	check_eq(a, b, "same commands, same hash")
	print("    evolution determinism hash: %d" % a)


static func _scripted_game() -> int:
	var w := H.evolution_world(7)
	w.complete_research(0, "acid_glands")
	var ids: Array[int] = []
	for i in 4:
		ids.append(w.spawn_unit("ant_soldier", 0, H.at(-3 + i * 2, -4)).id)
	w.issue(Command.mutate(0, 0, ids, H.first_id(w, 0, "evo_caste_chamber")))
	w.issue(Command.mutate(5, 0, H.first_id(w, 0, "ant_worker"), H.first_id(w, 0, "chitin_forge")))
	w.issue(Command.mutate(30, 0, [ids[3]] as Array[int], H.first_id(w, 0, "chitin_forge")))
	w.issue(Command.cancel_mutation(200, 0, [ids[2]] as Array[int]))
	w.run(900)
	return w.state_hash()


static func _record(aspects: Dictionary) -> EvoRecord:
	var r := EvoRecord.new()
	for a: String in aspects:
		r.aspects[a] = aspects[a]
		r.last_aspect = a
	return r
