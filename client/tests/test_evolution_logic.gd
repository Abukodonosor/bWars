## Evolution in the UI (scripts/ui/evolution_logic.gd and the tree view's
## layout), headless on the sim's evolution fixtures.
extends "res://sim/tests/test_case.gd"

const H = preload("res://sim/tests/helpers.gd")
const Logic = preload("res://scripts/ui/evolution_logic.gd")
const TreeView = preload("res://scripts/ui/evolution_tree_view.gd")
const Orders = preload("res://scripts/orders.gd")
const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")


func test_a_fighter_can_evolve_in_another_building() -> void:
	var w := H.evolution_world()
	var s: Entity = w.spawn_unit("ant_soldier", 0, H.at(0, 4))
	var opts := Logic.options(w, 0, [s.id] as Array[int])
	var ids := opts.map(func(o: Dictionary) -> String: return o["id"])
	check(ids.has("evo_soldier_to_major"), "type mutation listed: %s" % [ids])
	check(ids.has("infuse_evo_venom_nest"), "infusion in another building listed")
	check(ids.has("ascend_super_fx"), "ascension listed (locked)")
	for o in opts:
		if o["id"] == "ascend_super_fx":
			check(String(o["why"]).begins_with("Visit every mutation building"), "locked with the reason: %s" % o["why"])
		if o["id"] == "evo_soldier_to_major":
			check(o["ready"], "the major is ready")


func test_right_click_a_mutation_building_with_fighters() -> void:
	var w := H.evolution_world()
	var a: Entity = w.spawn_unit("ant_soldier", 0, H.at(0, 4))
	var b: Entity = w.spawn_unit("ant_soldier", 0, H.at(2, 4))
	var nest := w.get_entity(H.first_id(w, 0, "evo_venom_nest"))
	var cmds := Orders.smart(w, 0, [a.id, b.id] as Array[int], nest, nest.position)
	check_eq(cmds.size(), 1, "one group command")
	check_eq(cmds[0].type, Command.Type.MUTATE, "mutate, not move")
	for c in cmds:
		w.issue(c)
	w.step()
	check_eq(a.mutation_id, "infuse_evo_venom_nest", "soldier infuses")


func test_mixed_selection_and_mutate_pick() -> void:
	var w := H.evolution_world()
	var worker := H.first_id(w, 0, "ant_worker")
	var s: Entity = w.spawn_unit("ant_soldier", 0, H.at(0, 4))
	var forge := w.get_entity(H.first_id(w, 0, "chitin_forge"))
	var cmds := Logic.smart_commands(w, 0, [worker, s.id] as Array[int], forge)
	check_eq(cmds.size(), 1, "one command, per-unit steps in the sim")
	check_eq(cmds[0].unit_ids.size(), 2, "both go in")
	check_eq(Logic.pick_targets(w, 0, [s.id] as Array[int], "infuse_chitin_forge"), [forge.id] as Array[int], "the forge glows")
	var c := Logic.commands(w, 0, [worker, s.id] as Array[int], "infuse_chitin_forge", forge, false, "")
	check_eq(c[0].unit_ids, [s.id] as Array[int], "workers do not infuse")


func test_evolution_row_and_ready() -> void:
	var w := H.evolution_world()
	var s: Entity = w.spawn_unit("ant_soldier", 0, H.at(0, 4))
	w.issue(Command.mutate(0, 0, s.id, H.first_id(w, 0, "chitin_forge"), "infuse_chitin_forge"))
	H.step_until(w, "mutation_finished", 1000)
	var row := Logic.evolution_row(w, s.id)
	check_eq(row["element"], "metal", "metal from the forge")
	check_eq(row["traits"].size(), 1, "one trait")
	check_eq(row["progress_text"], "Super bug progress: 1/4 buildings", "progress text")
	check(Logic.ready_ids(w, 0, [s.id] as Array[int]).has(s.id), "can evolve again (major)")
	check(Logic.row_text(w, s, 0).contains("Ready to evolve"), "row says ready")
	check_eq(Logic.scout_aspect(w, s.id)["element"], "metal", "enemies see its element")


func test_tree_model_layout_and_ring() -> void:
	var w := H.evolution_world()
	var s: Entity = w.spawn_unit("ant_soldier", 0, H.at(0, 4))
	var m := Logic.tree_model(w, 0, "", [s.id] as Array[int], "evo_titan")
	check_eq(m["faction"], "ants", "faction")
	check(m["nodes"].has("evo_major"), "major node")
	check(m["nodes"]["ant_soldier"]["selected"], "selection marked")
	check(m["nodes"]["evo_titan"]["on_path"], "path to the clicked node lit")
	check_eq(m["nodes"]["ant_worker"]["owned"], 4, "owned count")
	check(not (m["super"] as Dictionary).is_empty(), "super node")
	check_eq((m["ring"]["elements"] as Array).size(), 4, "four elements")
	var water: Dictionary = (m["ring"]["elements"] as Array).filter(func(e: Dictionary) -> bool: return e["id"] == "water")[0]
	check_eq(water["beats"], "fire", "water beats fire")
	var r1 := TreeView.layout(m, Vector2(1600, 900))
	check_eq(r1, TreeView.layout(m, Vector2(1600, 900)), "layout is deterministic")
	check(r1.has("__super"), "super has a rect")
	check_eq(TreeView.ring_positions(4, Vector2.ZERO, 10.0).size(), 4, "ring positions")
