## Main base tiers on the shipped data: tier 2 buildings and castes wait for
## the base, workers upgrade the base in place (more supply, base_tier_2 for
## research gates), a cancel reverts and refunds; every race has its T2.
extends "test_case.gd"

const H = preload("helpers.gd")
const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Command = preload("res://sim/command.gd")
const DataLoader = preload("res://sim/data_loader.gd")
const Fixed = preload("res://sim/fixed.gd")

static var _data = null


func _world() -> World:
	if _data == null:
		_data = DataLoader.load_dir(DataLoader.default_data_dir())
	var w := World.new(_data, 1, 2)
	H.rich(w, 0)
	return w


func _workers(w: World, n: int) -> Array[int]:
	var ids: Array[int] = []
	for i in n:
		ids.append(w.spawn_unit("ant_worker", 0, H.at(-1.5 + i * 1.5, 6)).id)
	return ids


func test_tier_2_waits_for_the_base_upgrade() -> void:
	var w := _world()
	var hive := w.spawn_building("ant_hive", 0, H.at(0, 0))
	check_eq(w.base_tier(0), 1, "a fresh base is tier 1")
	var missing := w.missing_requirements(0, "ant_caste_chamber")
	check(missing.has("ant_great_mound"), "tier 2 building needs the Great Mound: %s" % [missing])
	check_eq(w.requirement_name("ant_great_mound"), "Base T2 (Queen's Great Mound)", "named as the base tier")
	var cap := w.supply_cap(0)
	w.issue(Command.build_group(0, 0, _workers(w, 2), "ant_great_mound", hive.position))
	check(H.run_until_event(w, "construction_finished", 20 * 120) >= 0, "the base regrows in place")
	check_eq(hive.type_id, "ant_great_mound", "same entity, new level")
	check_eq(w.base_tier(0), 2, "tier 2")
	check_eq(w.supply_cap(0), cap + 10, "+10 supply")
	check(w.research_of(0).has("base_tier_2"), "base_tier_2 opens research gates")
	check(not w.missing_requirements(0, "ant_caste_chamber").has("ant_great_mound"), "the base gate is open")


func test_cancel_reverts_and_refunds() -> void:
	var w := _world()
	var hive := w.spawn_building("ant_hive", 0, H.at(0, 0))
	var minerals: int = w.players[0]["minerals"]
	w.issue(Command.build_group(0, 0, _workers(w, 2), "ant_great_mound", hive.position))
	H.run_until_event(w, "construction_started", 20 * 30)
	check(hive.constructing and hive.type_id == "ant_great_mound", "upgrading")
	check(w.players[0]["minerals"] < minerals, "paid")
	w.issue(Command.cancel_build(w.tick, 0, hive.id))
	w.step()
	check_eq(hive.type_id, "ant_hive", "back to tier 1")
	check(not hive.constructing and hive.alive, "the base stays")
	check(w.players[0]["minerals"] > minerals - 200, "most of the cost back")


func test_every_race_has_a_tier_2_base() -> void:
	var data = DataLoader.load_dir(DataLoader.default_data_dir())
	var costs := {}
	for b in data.buildings.values():
		if b.base_tier == 1 and not b.upgrades_to.is_empty():
			var up = data.buildings[b.upgrades_to]
			check_eq(up.base_tier, 2, "%s -> %s is tier 2" % [b.id, up.id])
			check_eq(up.supply, b.supply + 10, "%s: +10 supply" % up.id)
			costs[b.faction] = int(up.cost.get("food", 0)) + int(up.cost.get("minerals", 0))
	for race in ["ants", "spiders", "termites", "centipedes", "wasps", "parasites"]:
		check(costs.has(race), "%s can upgrade its base" % race)
	check(costs.values().all(func(c) -> bool: return c == costs["ants"]), "comparable T2 cost: %s" % [costs])


## The altar (and anything else that requires the T1 base) stays buildable
## while the base regrows and after it reached T2.
func test_altar_buildable_during_and_after_the_upgrade() -> void:
	var w := _world()
	var hive := w.spawn_building("ant_hive", 0, H.at(0, 0))
	check(w.missing_requirements(0, "ant_royal_altar").is_empty(), "altar at T1")
	w.issue(Command.build_group(0, 0, _workers(w, 2), "ant_great_mound", hive.position))
	H.run_until_event(w, "construction_started", 20 * 30)
	check(hive.constructing, "upgrading")
	check(w.missing_requirements(0, "ant_royal_altar").is_empty(), "altar while the base regrows")
	H.run_until_event(w, "construction_finished", 20 * 120)
	check_eq(w.base_tier(0), 2, "T2")
	check(w.missing_requirements(0, "ant_royal_altar").is_empty(), "altar after T2")
