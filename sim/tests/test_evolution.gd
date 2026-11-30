## Mutation from any unit, chains, gating, cancel, slots and queues, groups,
## and the evolution record on top (traits, aspects, set bonuses, super form).
## Elements, the tree API and experience are in test_evolution_2.gd.
## Fixtures: sim/tests/fixtures_evolution over fixtures/.
extends "test_evolution_base.gd"


func test_fighter_mutates_in_a_building() -> void:
	var w := H.evolution_world()
	var s := _soldier(w)
	var before: Dictionary = w.players[0].duplicate()
	w.issue(Command.mutate(0, 0, [s.id], H.first_id(w, 0, "evo_caste_chamber")))
	var started := _until(w, "mutation_started")
	check(not started.is_empty(), "soldier entered")
	check(s.hidden and s.mutating, "inside the building")
	check_eq(w.players[0]["food"], before["food"] - 50, "cost paid on entry")
	var fin := _until(w, "mutation_finished")
	check_eq(fin.get("old_id"), s.id, "old id reported")
	var out: Entity = w.get_entity(int(fin.get("new_id", -1)))
	check(out != null and out.type_id == "evo_major", "came out as the Major")
	check(w.get_entity(s.id) == null, "old soldier gone")
	check(out != null and out.evolution != null and out.evolution.visited == (["evo_caste_chamber"] as Array[String]),
		"record lists the building")


func test_chain_a_b_c_through_three_buildings() -> void:
	var w := H.evolution_world()
	w.complete_research(0, "acid_glands")
	var worker := H.first_id(w, 0, "ant_worker")
	var soldier := _evolve(w, worker, "chitin_forge")
	check(soldier != null and soldier.type_id == "ant_soldier", "A: worker -> soldier")
	var major := _evolve(w, soldier.id, "evo_caste_chamber", "evo_soldier_to_major")
	check(major != null and major.type_id == "evo_major", "B: soldier -> major")
	var titan := _evolve(w, major.id, "evo_venom_nest", "evo_major_to_titan")
	check(titan != null and titan.type_id == "evo_titan", "C: major -> titan")
	if titan != null:
		check_eq(titan.evolution.visited, ["chitin_forge", "evo_caste_chamber", "evo_venom_nest"] as Array[String], "path kept")
		check_eq(titan.evolution.path.size(), 3, "three steps")
		check_eq(titan.evolution.rank_of("t_plating"), 1, "trait from step A carried")
		check_eq(titan.evolution.rank_of("t_bulk"), 1, "trait from step B carried")


func test_requirements_gate_the_order() -> void:
	var w := H.evolution_world()
	var nest := H.first_id(w, 0, "evo_venom_nest")
	var major := w.spawn_unit("evo_major", 0, H.at(-4, 4))
	# The Spire is there (evolution_world); without research it is locked.
	w.issue(Command.mutate(0, 0, major.id, nest, "evo_major_to_titan"))
	w.step()
	check_eq(String(_ev(w, "rejected").get("reason", "")), "Requires research: Acid Glands", "research gate")
	w.complete_research(0, "acid_glands")
	w.get_entity(H.first_id(w, 0, "evo_spire")).alive = false
	w.step()
	w.issue(Command.mutate(w.tick, 0, major.id, nest, "evo_major_to_titan"))
	w.step()
	check_eq(String(_ev(w, "rejected").get("reason", "")), "Requires Spire", "building gate")
	var s := _soldier(w)
	w.issue(Command.mutate(w.tick, 0, s.id, nest, "evo_soldier_to_titan_by_hero"))
	w.step()
	check_eq(String(_ev(w, "rejected").get("reason", "")), "Hero level 3", "hero level gate")
	var tree := EvolutionTree.new(w.data)
	check_eq(tree.locked_reason("evo_soldier_to_stalker", {"buildings": ["evo_spire"], "phase": "day"}), "Only at night", "time of day")
	check_eq(tree.locked_reason("evo_soldier_to_stalker", {"buildings": ["evo_spire"], "phase": "night"}), "", "open at night")


func test_cancel_inside_refunds_and_lets_the_unit_out() -> void:
	var w := H.evolution_world()
	var s := _soldier(w)
	var before: Dictionary = w.players[0].duplicate()
	w.issue(Command.mutate(0, 0, s.id, H.first_id(w, 0, "evo_caste_chamber")))
	_until(w, "mutation_started")
	w.run(10)
	w.issue(Command.cancel_mutation(w.tick, 0, [s.id] as Array[int]))
	w.step()
	var ev := _ev(w, "mutation_cancelled")
	check(not ev.is_empty(), "cancel event")
	check_eq(w.players[0], before, "full refund")
	check(not s.hidden and not s.mutating and s.order == Entity.Order.IDLE, "back outside, idle")
	check_eq(s.type_id, "ant_soldier", "still a soldier")
	w.run(200)
	check_eq(w.count_units(0, "evo_major"), 0, "no major")


func test_full_building_queues_at_the_door() -> void:
	var w := H.evolution_world()
	var chamber := H.first_id(w, 0, "evo_caste_chamber")
	var a := _soldier(w, -1, -4)
	var b := _soldier(w, 1, -4)
	w.issue(Command.mutate(0, 0, a.id, chamber))
	w.issue(Command.mutate(0, 0, b.id, chamber))
	var queued := _until(w, "mutation_queued")
	check(not queued.is_empty(), "second soldier waits (1 slot)")
	check_eq(w.mutations_in(chamber).size(), 1, "one inside")
	check_eq(w.mutation_queue(chamber).size(), 1, "one waiting")
	_until(w, "mutation_finished")
	var second := _until(w, "mutation_started", 200)
	check(not second.is_empty(), "the waiting one goes in when the slot frees")
	_until(w, "mutation_finished")
	check_eq(w.count_units(0, "evo_major"), 2, "both mutated")


func test_hp_ratio_is_kept() -> void:
	var w := H.evolution_world()
	var s := _soldier(w)
	s.hp = 60   # half of 120
	var out := _evolve(w, s.id, "evo_caste_chamber")
	check(out != null, "mutated")
	if out != null:
		# Major 200 + caste trait 40 = 240 max; half = 120.
		check_eq(w.max_hp(out), 240, "max HP with the trait")
		check_eq(out.hp, 120, "half HP kept")


func test_group_spreads_over_free_slots() -> void:
	var w := H.evolution_world()
	var second := w.spawn_building("evo_caste_chamber", 0, H.at(-10, -12))
	var first := H.first_id(w, 0, "evo_caste_chamber")
	var ids: Array[int] = []
	for i in 3:
		ids.append(_soldier(w, -2 + i * 2, -4).id)
	w.issue(Command.mutate(0, 0, ids, first))
	w.step()
	var targets := {}
	for id in ids:
		var t: int = w.get_entity(id).target_id
		targets[t] = int(targets.get(t, 0)) + 1
	check_eq(targets.get(first, 0), 2, "two head for the clicked chamber (one queues)")
	check_eq(targets.get(second.id, 0), 1, "one takes the other chamber's free slot")
	w.run(800)
	check_eq(w.count_units(0, "evo_major"), 3, "all three mutated")


func test_mixed_selection_evolves_per_type() -> void:
	var w := H.evolution_world()
	var worker := H.first_id(w, 0, "ant_worker")
	var s := _soldier(w, 6, 4)
	w.issue(Command.mutate(0, 0, [worker, s.id], H.first_id(w, 0, "chitin_forge")))
	w.step()
	check_eq(w.get_entity(worker).mutation_id, "ant_worker_to_soldier", "worker takes the type mutation")
	check_eq(s.mutation_id, "infuse_chitin_forge", "soldier infuses")
	w.run(600)
	check_eq(s.evolution.rank_of("t_plating") if s.evolution != null else 0, 1, "soldier kept its id and got plating")


func test_infusion_ranks_up_only_where_data_allows() -> void:
	var w := H.evolution_world()
	var s := _soldier(w)
	var base := w._armor(s)
	_evolve(w, s.id, "chitin_forge")
	check_eq(w._armor(s), base + 1, "plating rank 1")
	_evolve(w, s.id, "chitin_forge")
	check_eq(s.evolution.rank_of("t_plating"), 2, "revisit ranks up (max_rank 2)")
	check_eq(w._armor(s), base + 2, "plating rank 2")
	check_eq(s.evolution.aspects.get("metal", 0), 1, "no second aspect point on a revisit")
	w.issue(Command.mutate(w.tick, 0, s.id, H.first_id(w, 0, "chitin_forge")))
	w.step()
	check(String(_ev(w, "rejected").get("reason", "")).begins_with("nothing more to gain"), "max rank: refused")
	_evolve(w, s.id, "evo_venom_nest")
	w.issue(Command.mutate(w.tick, 0, s.id, H.first_id(w, 0, "evo_venom_nest")))
	w.step()
	check(not _ev(w, "rejected").is_empty(), "venom does not stack")
	check_eq(s.evolution.distinct(), 2, "two distinct buildings")


func test_visit_order_aspects_and_fork_pick() -> void:
	var w := H.evolution_world()
	var s := _soldier(w)
	_evolve(w, s.id, "evo_venom_nest")
	_evolve(w, s.id, "chitin_forge")
	check_eq(s.evolution.visited, ["evo_venom_nest", "chitin_forge"] as Array[String], "visit order")
	check_eq(s.evolution.dominant(), "metal", "tie: the latest aspect leads")
	_evolve(w, s.id, "evo_caste_chamber", "infuse_evo_caste_chamber", "water")
	check_eq(s.evolution.aspects.get("water", 0), 1, "fork: water picked")
	check_eq(s.evolution.aspects.get("earth", 0), 0, "fork: not earth")
	# A type mutation in a fork building gives the aspect to the new unit.
	var t := _evolve(w, _soldier(w, 2, 4).id, "evo_caste_chamber")
	check(t != null and t.type_id == "evo_major", "type mutation by default")
	if t != null:
		check_eq(t.evolution.aspects.get("earth", 0), 1, "fork default: first aspect (earth)")


func test_set_bonus_thresholds() -> void:
	var w := H.evolution_world()
	var s := _soldier(w)
	_evolve(w, s.id, "chitin_forge")
	check_eq(w.max_hp(s), 120, "one building: no set bonus")
	check_eq(w.evolution.display_name(s), "Metal %s" % w.data.units["ant_soldier"].name, "element name")
	_evolve(w, s.id, "evo_venom_nest")
	check_eq(w.max_hp(s), 130, "two buildings: Elite +10 HP")
	check(w.evolution.display_name(s).begins_with("Elite"), "Elite in the name")
	var armor := w._armor(s)
	_evolve(w, s.id, "evo_spire")
	check_eq(w._armor(s), armor + 1, "three buildings: Apex +1 armor")
	check(w.evolution.display_name(s).begins_with("Apex"), "Apex in the name")


## Runs a soldier through all four buildings with the given fork pick at the
## Caste Chamber; returns it.
static func _full_path(w, x: float, chamber_pick: String) -> Entity:
	var s := _soldier(w, x, 4)
	_evolve(w, s.id, "chitin_forge")
	_evolve(w, s.id, "evo_caste_chamber", "infuse_evo_caste_chamber", chamber_pick)
	_evolve(w, s.id, "evo_spire")
	_evolve(w, s.id, "evo_venom_nest")
	return s


func test_super_form_needs_every_building_and_has_a_cap() -> void:
	var w := H.evolution_world()
	var s := _soldier(w)
	_evolve(w, s.id, "chitin_forge")
	w.issue(Command.mutate(w.tick, 0, s.id, H.first_id(w, 0, "evo_spire"), "ascend_super_fx"))
	w.step()
	check_eq(String(_ev(w, "rejected").get("reason", "")), "Visit every mutation building (1/4)", "progress in the reason")
	var full := _full_path(w, 2, "earth")
	check_eq(full.evolution.distinct(), 4, "all four visited")
	check_eq(w.evolution.progress(full)["total"], 4, "four buildings in the set")
	# Water came from the Spire, earth from the chamber: all four elements.
	var sup := _evolve(w, full.id, "evo_spire", "ascend_super_fx")
	check(sup != null and sup.type_id == "evo_super_fire", "fire dominant (latest) -> fire variant")
	if sup != null:
		check_eq(sup.evolution.distinct(), 4, "record carried into the super form")
	var other := _full_path(w, 4, "earth")
	w.issue(Command.mutate(w.tick, 0, other.id, H.first_id(w, 0, "evo_spire"), "ascend_super_fx"))
	w.step()
	check_eq(String(_ev(w, "rejected").get("reason", "")), "Apex Bug limit reached (1)", "cap 1")
