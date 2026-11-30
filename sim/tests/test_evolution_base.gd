## Shared fixtures for the evolution suites (test_evolution.gd and
## test_evolution_2.gd), split to keep each file under the line limit.
extends "test_case.gd"

const H = preload("helpers.gd")
const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")
const Fixed = preload("res://sim/fixed.gd")
const EvoRecord = preload("res://sim/evo_record.gd")
const EvolutionTree = preload("res://sim/evolution_tree.gd")


static func _ev(w, type: String) -> Dictionary:
	for ev in w.events:
		if ev["type"] == type:
			return ev
	return {}


## Steps until `type`; returns the event ({} after `limit` ticks).
static func _until(w, type: String, limit := 3000) -> Dictionary:
	return H.step_until(w, type, limit)


static func _soldier(w, x := 0.0, y := 4.0, owner := 0) -> Entity:
	return w.spawn_unit("ant_soldier", owner, H.at(x, y))


## Runs one unit through a step and returns the unit that came out.
static func _evolve(w, unit_id: int, building_type: String, mut_id := "", aspect := "") -> Entity:
	w.issue(Command.mutate(w.tick, 0, unit_id, H.first_id(w, 0, building_type), mut_id, false, aspect))
	var ev := _until(w, "mutation_finished")
	return w.get_entity(int(ev["new_id"])) if not ev.is_empty() else null
