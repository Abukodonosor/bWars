## Cancel and demolish with race costs (sim/cancellation.gd, docs/CANCEL.md).
extends "test_case.gd"

const H = preload("helpers.gd")
const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Command = preload("res://sim/command.gd")
const DataLoader = preload("res://sim/data_loader.gd")
const CancelRules = preload("res://sim/cancel_rules.gd")

static var _shipped = null


func _bank(w: World, p: int) -> Dictionary:
	return w.players[p].duplicate()


func _site(w: World, progress_pct: int) -> Entity:
	var site := w.spawn_building("chitin_forge", 0, H.at(0, 14), true)
	site.build_progress = site.build_total * progress_pct / 100
	for i in 2:
		var u := w.spawn_unit("ant_worker", 0, H.at(-2 + i * 4, 18))
		w.issue(Command.join_build(w.tick, 0, [u.id] as Array[int], site.id))
	w.run(20 * 6)
	return site


func test_race_rules_from_data() -> void:
	if _shipped == null:
		_shipped = DataLoader.load_dir(DataLoader.default_data_dir())
	var d = _shipped
	var expect := {"ant_hive": [75, 0, 100], "spider_nest": [70, 0, 100], "termite_mound_cathedral": [50, 0, 90],
		"centipede_hollow": [75, 250, 100], "wasp_paper_nest": [60, 300, 100], "parasite_host_mound": [65, 400, 90]}
	for id: String in expect:
		var b = d.buildings[id]
		check_eq([CancelRules.refund_pct(d, b, "construction"), CancelRules.worker_loss_milli(d, b),
			CancelRules.refund_pct(d, b, "queue")], expect[id], id)
		check_eq(CancelRules.refund_pct(d, b, "upgrade"), 90, id + " upgrade")
		check_eq(CancelRules.refund_pct(d, b, "demolish"), 30, id + " demolish")


func test_construction_refund_and_crew_survives_early() -> void:
	var w := H.make_world(1)
	w.data.factions["ants"].cancel_rules = {"construction": {"refund_pct": 60, "worker_loss": 1.0}}
	var site := _site(w, 10)
	var before := _bank(w, 0)
	var workers := w.count_units(0, "ant_worker")
	w.issue(Command.cancel_build(w.tick, 0, site.id))
	w.run(2)
	var cost: Dictionary = w.data.buildings["chitin_forge"].cost
	for k: String in cost:
		check_eq(w.players[0][k] - before[k], int(cost[k]) * 60 / 100, "refund " + k)
	check_eq(w.count_units(0, "ant_worker"), workers, "under 30 %: the builders survive")


func test_worker_loss_after_30_percent() -> void:
	var w := H.make_world(1)
	w.data.factions["ants"].cancel_rules = {"construction": {"refund_pct": 60, "worker_loss": 1.0}}
	var site := _site(w, 50)
	var workers := w.count_units(0, "ant_worker")
	var crew := site.build_slots.filter(func(x: int) -> bool: return x >= 0).size()
	check(crew >= 1, "someone is building")
	w.issue(Command.cancel_build(w.tick, 0, site.id))
	var ev := H.step_until(w, "construction_cancelled", 3)
	w.run(2)
	check_eq((ev.get("workers_lost", []) as Array).size(), crew, "every builder rolled and lost (chance 1.0)")
	check_eq(w.count_units(0, "ant_worker"), workers - crew, "builders gone")
	w.data.factions["ants"].cancel_rules = {}


func test_queue_slot_cancel() -> void:
	var w := H.make_world(1)
	H.rich(w, 0)
	var hive := H.first_id(w, 0, "ant_hive")
	for i in 3:
		w.issue(Command.train(w.tick, 0, hive, "ant_worker"))
	w.run(2)
	var b := w.get_entity(hive)
	check_eq(b.production.size(), 3, "three queued")
	var used := w.supply_used(0)
	var before := _bank(w, 0)
	w.issue(Command.cancel_queue_slot(w.tick, 0, hive, 1))
	w.run(1)
	check_eq(b.production.size(), 2, "one slot removed")
	check_eq(w.players[0]["food"] - before["food"], 50, "queue refund 100 % (ants)")
	check(w.supply_used(0) < used, "supply freed")
	w.issue(Command.cancel_queue_slot(w.tick, 0, hive, 9))
	w.run(1)
	check(H.has_event(w, "rejected"), "bad slot is rejected")
	check_eq(b.production.size(), 2, "bad slot changes nothing")


func test_demolish_pays_over_time_and_can_be_cancelled() -> void:
	var w := H.make_world(1)
	var forge := H.first_id(w, 0, "chitin_forge")
	var cost: Dictionary = w.data.buildings["chitin_forge"].cost
	var before := _bank(w, 0)
	w.issue(Command.demolish(w.tick, 0, forge))
	w.run(20 * 5 + 1)
	var mid: int = w.players[0]["minerals"] - before["minerals"]
	check(mid > 0 and mid < int(cost.get("minerals", 0)) * 30 / 100, "paid out part way: %d" % mid)
	w.issue(Command.cancel_build(w.tick, 0, forge))
	w.run(20 * 10)
	check(w.get_entity(forge) != null and w.get_entity(forge).alive, "cancelled: still standing")
	check_eq(w.players[0]["minerals"] - before["minerals"], mid, "keeps what was paid, no more")
	var hive := H.first_id(w, 1, "ant_hive")
	var b1 := _bank(w, 1)
	w.issue(Command.demolish(w.tick, 1, hive))
	check(H.step_until(w, "demolished", 20 * 11).get("id", -1) == hive, "demolished after its time")
	var hc: Dictionary = w.data.buildings["ant_hive"].cost
	for k: String in hc:
		check_eq(w.players[1][k] - b1[k], int(hc[k]) * 30 / 100, "exact demolish refund " + k)


func test_upgrade_cancel_refunds_90() -> void:
	if _shipped == null:
		_shipped = DataLoader.load_dir(DataLoader.default_data_dir())
	var w := World.new(_shipped, 1, 2)
	H.rich(w, 0)
	var hive := w.spawn_building("ant_hive", 0, H.at(0, 0))
	var ids: Array[int] = []
	for i in 2:
		ids.append(w.spawn_unit("ant_worker", 0, H.at(-1.5 + i * 1.5, 6)).id)
	w.issue(Command.build_group(0, 0, ids, "ant_great_mound", hive.position))
	H.run_until_event(w, "construction_started", 20 * 30)
	var before := _bank(w, 0)
	w.issue(Command.cancel_upgrade(w.tick, 0, hive.id))
	check(not H.step_until(w, "upgrade_cancelled", 3).is_empty(), "upgrade cancelled")
	check_eq(hive.type_id, "ant_hive", "back to T1")
	var cost: Dictionary = _shipped.buildings["ant_great_mound"].cost
	for k: String in cost:
		check_eq(w.players[0][k] - before[k], int(cost[k]) * 90 / 100, "upgrade refund " + k)
