## Fusion buildings: a worker and a warrior go in, one unit comes out
## (sim/mutation_fusion.gd). Fixture: fixtures_fusion (evo_fusion_pit, evo_fuse_worker_warrior).
extends "test_case.gd"

const H = preload("helpers.gd")
const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")
const Fixed = preload("res://sim/fixed.gd")
const Inputs = preload("res://sim/mutation_inputs.gd")

const FUSE := "evo_fuse_worker_warrior"


static func _world() -> Array:
	var w := H.evolution_world(1, true)
	var pit := w.spawn_building("evo_fusion_pit", 0, H.at(-10, 10))
	return [w, pit]


static func _ev(w, type: String) -> Dictionary:
	for ev in w.events:
		if ev["type"] == type:
			return ev
	return {}


func test_needs_text_and_assign() -> void:
	var w := H.evolution_world(1, true)
	var m = w.data.mutations[FUSE]
	check(m.is_fusion(), "two inputs")
	check_eq(Inputs.needs_text(w.data, m), "Needs: 1 Worker + 1 Warrior", "needs text")
	var a := Inputs.assign(w.data, m, [[5, "ant_worker"]])
	check_eq(Inputs.missing_text(w.data, a["missing"]), "Needs 1 more Warrior", "missing text")
	check(Inputs.assign(w.data, m, [[5, "ant_worker"], [6, "ant_soldier"]])["ok"], "worker + soldier fill it")


func test_worker_waits_for_a_warrior_then_they_fuse() -> void:
	var r := _world()
	var w = r[0]
	var pit: Entity = r[1]
	# The warrior is evolved first: a held worker gives up after the pit's
	# input_timeout (10 s), far shorter than a forge infusion.
	var s: Entity = w.spawn_unit("ant_soldier", 0, H.at(-10, 6))
	_evolve_soldier(w, s)
	s = w.get_entity(_last_new_id)
	var worker := H.first_id(w, 0, "ant_worker")
	w.issue(Command.mutate(w.tick, 0, worker, pit.id, FUSE))
	var waiting := H.step_until(w, "fusion_waiting", 1500)
	check_eq(waiting.get("text"), "Needs 1 more Warrior", "message names the missing input")
	check(w.get_entity(worker).fusion_held and w.get_entity(worker).hidden, "held inside")
	w.issue(Command.mutate(w.tick, 0, s.id, pit.id, FUSE))
	var started := H.step_until(w, "mutation_started", 1500)
	check_eq((started.get("inputs", []) as Array).size(), 2, "both inputs in the group")
	var fused := H.step_until(w, "fused", 200)
	check(not fused.is_empty(), "fused")
	var out: Entity = w.get_entity(int(fused["outputs"][0]))
	check(out != null and out.type_id == "evo_titan", "one titan out")
	check(w.get_entity(worker) == null and w.get_entity(s.id) == null, "both inputs consumed")
	check(out.evolution != null and out.evolution.visited.has("chitin_forge"), "warrior's record carried")


## Gives the soldier a record (one forge infusion) so the combine has something to carry.
## The unit that came out of the last _evolve_soldier (an infusion keeps the
## type but may issue a new id).
static var _last_new_id := -1


static func _evolve_soldier(w, s: Entity) -> void:
	w.issue(Command.mutate(w.tick, 0, s.id, H.first_id(w, 0, "chitin_forge"), "infuse_chitin_forge"))
	var ev := H.step_until(w, "mutation_finished", 1500)
	_last_new_id = int(ev.get("new_id", s.id))


func test_cancel_held_and_running() -> void:
	var r := _world()
	var w = r[0]
	var pit: Entity = r[1]
	var worker := H.first_id(w, 0, "ant_worker")
	w.issue(Command.mutate(0, 0, worker, pit.id, FUSE))
	H.step_until(w, "fusion_waiting", 1500)
	w.issue(Command.cancel_mutation(w.tick, 0, [worker] as Array[int]))
	w.step()
	var u: Entity = w.get_entity(worker)
	check(not u.fusion_held and not u.hidden and u.order == Entity.Order.IDLE, "held worker came out")
	check(pit.fusion_buffer.is_empty(), "buffer empty")
	var s: Entity = w.spawn_unit("ant_soldier", 0, H.at(-10, 6))
	var before: Dictionary = w.players[0].duplicate()
	w.issue(Command.mutate(w.tick, 0, [worker, s.id] as Array[int], pit.id, FUSE))
	H.step_until(w, "mutation_started", 1500)
	w.issue(Command.cancel_mutation(w.tick, 0, [s.id] as Array[int]))
	w.step()
	check_eq(w.players[0], before, "refunded")
	check(not u.mutating and not s.mutating and not u.hidden and not s.hidden, "both out")


func test_partial_group_times_out() -> void:
	var r := _world()
	var w = r[0]
	var pit: Entity = r[1]
	var worker := H.first_id(w, 0, "ant_worker")
	w.issue(Command.mutate(0, 0, worker, pit.id, FUSE))
	H.step_until(w, "fusion_waiting", 1500)
	var t := H.step_until(w, "fusion_timeout", 12 * Fixed.TICK_RATE)
	check(not t.is_empty(), "timed out after 10 s")
	check(not w.get_entity(worker).hidden, "back outside")


func test_fusion_supply_and_hash() -> void:
	var a := _game()
	check(a != -1, "supply: 2 inputs out, the 3-supply output in")
	check_eq(a, _game(), "deterministic")


static func _game() -> int:
	var r := _world()
	var w = r[0]
	var pit: Entity = r[1]
	var s: Entity = w.spawn_unit("ant_soldier", 0, H.at(-10, 6))
	var used: int = w.supply_used(0)
	w.issue(Command.mutate(0, 0, [H.first_id(w, 0, "ant_worker"), s.id] as Array[int], pit.id, FUSE))
	H.step_until(w, "mutation_started", 1500)
	if w.supply_used(0) != used - 2 + 3:
		return -1
	w.run(200)
	return w.state_hash()
