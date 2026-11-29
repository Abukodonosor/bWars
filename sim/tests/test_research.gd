## Research at buildings (sim/research.gd) on the shipped data: cost, time and
## effect of a level, hero lines (Mastery cooldowns), Ascension gating the
## hybrid form, the stage 1 hero limit, and the eco hero's work-speed aura.
extends "test_case.gd"

const H = preload("helpers.gd")
const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Command = preload("res://sim/command.gd")
const DataLoader = preload("res://sim/data_loader.gd")
const Fixed = preload("res://sim/fixed.gd")

static var _data = null


static func _real():
	if _data == null:
		_data = DataLoader.load_dir(DataLoader.default_data_dir())
	return _data


func _world() -> World:
	var w := World.new(_real(), 1, 2)
	H.rich(w, 0)
	return w


func test_a_level_costs_takes_time_and_applies() -> void:
	var w := _world()
	var spire := w.spawn_building("ant_upgrade_spire", 0, H.at(0, 0))
	var soldier := w.spawn_unit("ant_soldier", 0, H.at(6, 0))
	var base: int = w.abilities.attack_damage(soldier, w.data.units["ant_soldier"].attack_damage)
	var food: int = w.players[0]["food"]
	w.issue(Command.research(0, 0, spire.id, "ant_upgrade_mandibles"))
	w.step()
	check(w.players[0]["food"] < food, "the level is paid at the start")
	check(not w.research_sys.progress(spire).is_empty(), "the spire is researching")
	w.issue(Command.research(w.tick, 0, spire.id, "ant_upgrade_carapace"))
	w.step()
	check(H.events_of(w, "rejected").size() == 1, "one research at a time per building")
	var done := H.run_until_event(w, "research_done", 20 * 120)
	check(done >= 0 and w.research_sys.level_of(0, "ant_upgrade_mandibles") == 1, "level 1 done")
	check(w.abilities.attack_damage(soldier, w.data.units["ant_soldier"].attack_damage) > base,
		"melee damage went up for the melee soldier")


func test_ascension_gates_the_hybrid_form() -> void:
	var w := _world()
	var q := w.spawn_unit("hero_queen_ant", 0, H.at(0, 0))
	var r = w.heroes.record_of(q)
	w.heroes.add_xp(q, 5000)
	check(r.level >= 5, "level 5 reached (%d)" % r.level)
	check(q.type_id == "hero_queen_ant", "still the base form without Ascension I")
	check_eq(w.heroes.waiting_form(r), "Needs Ascension I", "the card says why")
	w.complete_research(0, "hero_ascension_1")
	w.heroes.on_research(0)
	check(q.type_id == w.data.heroes["hero_queen_ant"].forms[0]["id"], "evolves once researched (%s)" % q.type_id)
	check_eq(w.heroes.waiting_form(r), "", "nothing waiting")


func test_mastery_shortens_hero_cooldowns() -> void:
	var w := _world()
	var q := w.spawn_unit("hero_queen_ant", 0, H.at(0, 0))
	var ab := "queen_formic_spray"
	q.ability_state.levels[ab] = 1
	var before: int = w.abilities.cooldown_total(q, ab)
	w.research_sys.levels[0]["ant_hero_mastery"] = 1
	check(w.abilities.cooldown_total(q, ab) < before, "Mastery I: %d < %d" % [w.abilities.cooldown_total(q, ab), before])


func test_two_heroes_at_most() -> void:
	var w := _world()
	check_eq(w.heroes.max_heroes(0, "hero_queen_ant"), 2, "stage 1 hero limit")
	w.spawn_unit("hero_queen_ant", 0, H.at(0, 0))
	w.spawn_unit("hero_dung_beetle_forager", 0, H.at(3, 0))
	check_eq(w.heroes.train_error(0, "hero_wood_ant_chemist"), "hero limit reached", "a third is refused")


func test_eco_aura_speeds_harvest_and_building() -> void:
	var w := _world()
	var hero := w.spawn_unit("hero_dung_beetle_forager", 0, H.at(0, 0))
	w.abilities.on_abilities_changed(hero)
	var worker := w.spawn_unit("ant_worker", 0, H.at(1, 0))
	w.run(3)
	check(w.abilities.work_bonus(worker, "gather") >= 20, "Bounty Aura: gather bonus (%d)" % w.abilities.work_bonus(worker, "gather"))
	check(w.abilities.work_bonus(worker, "build") >= 20, "Bounty Aura: build bonus (%d)" % w.abilities.work_bonus(worker, "build"))
	var far := w.spawn_unit("ant_worker", 0, H.at(40, 40))
	w.run(3)
	check_eq(w.abilities.work_bonus(far, "gather"), 0, "outside the aura: no bonus")
