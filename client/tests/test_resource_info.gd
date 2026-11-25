## Resource node info for the HUD (remaining, gatherers, depletion ETA),
## income per minute, and node selection rules. Headless, no scene tree.
extends "res://sim/tests/test_case.gd"

const H = preload("res://sim/tests/helpers.gd")
const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")
const Fixed = preload("res://sim/fixed.gd")
const ResourceInfo = preload("res://scripts/resource_info.gd")
const IncomeTracker = preload("res://scripts/income_tracker.gd")
const Selection = preload("res://scripts/selection.gd")


func test_idle_node_reports_amounts_and_no_eta() -> void:
	var w := H.make_world(1)
	var node := w.spawn_resource("minerals", 2000, H.at(6, 6))
	node.resource_amount = 1450
	var i := ResourceInfo.info(w, node, 0)
	check_eq(i["name"], "Mineral Crystal", "name")
	check_eq([i["remaining"], i["max"]], [1450, 2000], "1450 / 2000")
	check(is_equal_approx(i["fraction"], 0.725) and not i["low"], "fraction 0.725, not low")
	check_eq(i["gatherers"], 0, "nobody gathering")
	check_eq(i["eta_seconds"], -1.0, "no estimate without gatherers")
	check_eq(ResourceInfo.display_name("food"), "Food Source", "food name")


func test_gatherers_counted_and_eta_estimated() -> void:
	var w := H.make_world(1)
	var node := w.spawn_resource("minerals", 600, H.at(4, 6))
	var workers := H.ids_of(w, 0, "ant_worker")
	w.issue(Command.gather(0, 0, workers.slice(0, 3), node.id))
	w.step()
	var i := ResourceInfo.info(w, node, 0)
	check_eq(i["gatherers"], 3, "three gathering")
	check_eq(i["own_gatherers"], 3, "all mine")
	check(i["per_minute"] > 0.0 and i["eta_seconds"] > 0.0, "a rate and an ETA (%.0f/min, %.0fs)" % [i["per_minute"], i["eta_seconds"]])
	# The estimate should be in the right ballpark of what really happens.
	var start := node.resource_amount
	w.run(60 * Fixed.TICK_RATE)
	var mined := start - (node.resource_amount if w.get_entity(node.id) != null else 0)
	check(mined > i["per_minute"] * 0.5 and mined < i["per_minute"] * 1.6,
		"estimated %.0f/min vs %d mined in a minute" % [i["per_minute"], mined])
	var two := ResourceInfo.info(w, node, 1)
	check_eq(two["own_gatherers"], 0, "counted per player")


func test_low_flag_and_eta_format() -> void:
	var w := H.make_world(1)
	var node := w.spawn_resource("food", 1000, H.at(6, 6))
	node.resource_amount = 250
	check(ResourceInfo.info(w, node)["low"], "25% left is low")
	check_eq(ResourceInfo.format_eta(65.2), "1:06", "minutes")
	check_eq(ResourceInfo.format_eta(9.0), "9s", "seconds")
	check_eq(ResourceInfo.format_eta(-1.0), "", "unknown")
	check_eq(ResourceInfo.depleted_message("minerals"), "Mineral patch depleted", "notice text")


func test_income_per_minute_from_deposits_and_buildings() -> void:
	var w := H.make_world(1)
	var t = IncomeTracker.new()
	check_eq(t.per_minute(w, 0).get("minerals", 0), 0, "nothing yet")
	w.tick = 30 * Fixed.TICK_RATE
	t.record(10 * Fixed.TICK_RATE, "minerals", 50)
	t.record(20 * Fixed.TICK_RATE, "minerals", 50)
	check_eq(t.per_minute(w, 0)["minerals"], 200, "100 in the first 30 s = 200/min")
	w.tick = 75 * Fixed.TICK_RATE
	check_eq(t.per_minute(w, 0).get("minerals", 0), 50, "only deposits from the last minute count")
	var feeder := w.spawn_building("ant_feeder", 0, H.at(-10, -10))
	check_eq(t.per_minute(w, 0).get("food", 0), w.data.buildings["ant_feeder"].income.get("food", 0),
		"building income added")
	feeder.constructing = true
	check_eq(t.per_minute(w, 0).get("food", 0), 0, "unfinished buildings earn nothing")


func test_click_selects_a_node_but_box_ignores_it() -> void:
	var w := H.make_world(1)
	var sel := Selection.new(w, 0)
	var node := w.spawn_resource("minerals", 1500, H.at(6, 6))
	sel.click(node, false)
	check_eq(sel.ids, [node.id] as Array[int], "left-click selects the node")
	check(not sel.is_commandable(), "a node takes no orders")
	var worker := w.get_entity(H.first_id(w, 0, "ant_worker"))
	sel.box([node, worker] as Array[Entity], false)
	check_eq(sel.ids, [worker.id] as Array[int], "box selection skips nodes")
	sel.box([node] as Array[Entity], false)
	check(sel.ids.is_empty(), "a box over only a node selects nothing")
