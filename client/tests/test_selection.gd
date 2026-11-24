extends "res://sim/tests/test_case.gd"

const H = preload("res://sim/tests/helpers.gd")
const Selection = preload("res://scripts/selection.gd")
const Entity = preload("res://sim/entity.gd")
const Command = preload("res://sim/command.gd")


func _setup() -> Array:
	var w := H.make_world(1)
	return [w, Selection.new(w, 0)]


func _entities(w, ids: Array[int]) -> Array[Entity]:
	var out: Array[Entity] = []
	for id in ids:
		out.append(w.get_entity(id))
	return out


func test_click_selects_one_and_empty_click_clears() -> void:
	var s: Array = _setup()
	var w = s[0]
	var sel: Selection = s[1]
	var a := H.first_id(w, 0, "ant_worker")
	sel.click(w.get_entity(a), false)
	check_eq(sel.ids, [a] as Array[int], "one selected")
	sel.click(null, false)
	check(sel.is_empty(), "cleared")


func test_shift_click_toggles_own_units() -> void:
	var s: Array = _setup()
	var w = s[0]
	var sel: Selection = s[1]
	var ws := H.ids_of(w, 0, "ant_worker")
	sel.click(w.get_entity(ws[0]), false)
	sel.click(w.get_entity(ws[1]), true)
	check_eq(sel.ids, [ws[0], ws[1]] as Array[int], "added")
	sel.click(w.get_entity(ws[0]), true)
	check_eq(sel.ids, [ws[1]] as Array[int], "toggled off")
	sel.click(null, true)
	check_eq(sel.ids, [ws[1]] as Array[int], "shift-click on ground keeps selection")


func test_enemy_is_inspect_only_and_not_mixed() -> void:
	var s: Array = _setup()
	var w = s[0]
	var sel: Selection = s[1]
	var mine := H.first_id(w, 0, "ant_worker")
	var enemy := H.first_id(w, 1, "ant_worker")
	sel.click(w.get_entity(enemy), false)
	check_eq(sel.ids, [enemy] as Array[int], "enemy can be inspected")
	check(not sel.is_commandable(), "enemy is not commandable")
	sel.click(w.get_entity(mine), true)
	check_eq(sel.ids, [mine] as Array[int], "shift-click replaces an inspected enemy")
	sel.click(w.get_entity(enemy), true)
	check_eq(sel.ids, [enemy] as Array[int], "shift-click on enemy never mixes owners")


func test_box_prefers_units_over_buildings() -> void:
	var s: Array = _setup()
	var w = s[0]
	var sel: Selection = s[1]
	var hive := H.first_id(w, 0, "ant_hive")
	var ws := H.ids_of(w, 0, "ant_worker")
	var enemy := H.first_id(w, 1, "ant_worker")
	sel.box(_entities(w, [hive, ws[0], ws[1], enemy]), false)
	check_eq(sel.ids, [ws[0], ws[1]] as Array[int], "own units only")
	sel.box(_entities(w, [hive, enemy]), false)
	check_eq(sel.ids, [hive] as Array[int], "buildings when no units in box")
	sel.box([] as Array[Entity], false)
	check(sel.is_empty(), "empty box clears")


func test_shift_box_adds() -> void:
	var s: Array = _setup()
	var w = s[0]
	var sel: Selection = s[1]
	var ws := H.ids_of(w, 0, "ant_worker")
	sel.box(_entities(w, [ws[0]]), false)
	sel.box(_entities(w, [ws[0], ws[2]]), true)
	check_eq(sel.ids, [ws[0], ws[2]] as Array[int], "union without duplicates")


func test_select_same_type_on_screen() -> void:
	var s: Array = _setup()
	var w = s[0]
	var sel: Selection = s[1]
	var soldier: Entity = w.spawn_unit("ant_soldier", 0, H.at(1, 1))
	var ws := H.ids_of(w, 0, "ant_worker")
	var on_screen := _entities(w, [ws[0], ws[1], ws[2], soldier.id, H.first_id(w, 1, "ant_worker")])
	sel.select_same_type(w.get_entity(ws[1]), on_screen, false)
	check_eq(sel.ids, [ws[0], ws[1], ws[2]] as Array[int], "only own workers that are on screen")


func test_control_groups() -> void:
	var s: Array = _setup()
	var w = s[0]
	var sel: Selection = s[1]
	var ws := H.ids_of(w, 0, "ant_worker")
	sel.box(_entities(w, [ws[0], ws[1]]), false)
	sel.assign_group(1)
	sel.click(w.get_entity(ws[2]), false)
	sel.add_to_group(2)
	check(sel.recall_group(1), "recall 1")
	check_eq(sel.ids, [ws[0], ws[1]] as Array[int], "group 1")
	sel.add_to_group(2)
	check_eq(sel.ids, [ws[2], ws[0], ws[1]] as Array[int], "shift+2 adds and selects")
	check(not sel.recall_group(5), "empty group does nothing")
	check_eq(sel.ids.size(), 3, "selection unchanged")


func test_mutation_keeps_group_slot() -> void:
	var s: Array = _setup()
	var w = s[0]
	var sel: Selection = s[1]
	var worker := H.first_id(w, 0, "ant_worker")
	sel.click(w.get_entity(worker), false)
	sel.assign_group(3)
	w.add_resources(0, {"food": 500, "minerals": 500})
	w.issue(Command.mutate(0, 0, worker, H.first_id(w, 0, "chitin_forge")))
	H.run_until_event(w, "mutation_started")
	sel.prune()
	check(sel.is_empty(), "hidden worker leaves the selection")
	check_eq(sel.groups[3], [worker] as Array[int], "but stays in its group")
	H.run_until_event(w, "mutated")
	var soldier := H.first_id(w, 0, "ant_soldier")
	sel.replace_id(worker, soldier)
	sel.prune()
	check(sel.recall_group(3), "group recalls")
	check_eq(sel.ids, [soldier] as Array[int], "soldier took the worker's slot")


func test_prune_drops_dead() -> void:
	var s: Array = _setup()
	var w = s[0]
	var sel: Selection = s[1]
	var node: Entity = w.spawn_resource("food", 5, H.at(2, 2))
	sel.click(node, false)
	sel.assign_group(4)
	var worker := H.first_id(w, 0, "ant_worker")
	w.issue(Command.gather(0, 0, [worker], node.id))
	H.run_until_event(w, "depleted")
	sel.prune()
	check(sel.is_empty(), "depleted node deselected")
	check(sel.groups[4].is_empty(), "and removed from groups")


func test_changed_signal() -> void:
	var s: Array = _setup()
	var w = s[0]
	var sel: Selection = s[1]
	var count := [0]
	sel.changed.connect(func() -> void: count[0] += 1)
	var a: Entity = w.get_entity(H.first_id(w, 0, "ant_worker"))
	sel.click(a, false)
	sel.click(a, false)
	check_eq(count[0], 1, "re-selecting the same set does not re-emit")


func test_tab_subgroups() -> void:
	var s: Array = _setup()
	var w = s[0]
	var sel: Selection = s[1]
	var soldier: Entity = w.spawn_unit("ant_soldier", 0, H.at(1, 1))
	var ws := H.ids_of(w, 0, "ant_worker")
	var hive := H.first_id(w, 0, "ant_hive")
	sel.box(_entities(w, [ws[0], soldier.id, ws[1]]), false)
	check_eq(sel.subgroup_types(), ["ant_soldier", "ant_worker"] as Array[String], "types sorted, units first")
	check_eq(sel.active_type(), "ant_soldier", "first subgroup active")
	check_eq(sel.active_ids(), [soldier.id] as Array[int], "active ids")
	sel.cycle_subgroup()
	check_eq(sel.active_ids(), [ws[0], ws[1]] as Array[int], "Tab -> workers")
	sel.cycle_subgroup()
	check_eq(sel.active_type(), "ant_soldier", "wraps around")
	sel.cycle_subgroup(true)
	check_eq(sel.active_type(), "ant_worker", "shift+Tab goes back")
	sel.click(w.get_entity(hive), false)
	check_eq(sel.active_subgroup, 0, "new selection resets the subgroup")
