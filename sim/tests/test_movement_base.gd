## Shared fixtures for the movement suites (test_movement.gd and
## test_movement_2.gd), split to keep each file under the line limit.
extends "test_case.gd"

const H = preload("helpers.gd")
const Scenarios = preload("movement_scenarios.gd")
const Bench = preload("bench_movement.gd")
const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")
const World = preload("res://sim/world.gd")
const Fixed = preload("res://sim/fixed.gd")

## Largest overlap tolerated between two settled units (0.02 world units).
const EPS := 20


func _ground_overlap(w: World, slack: int) -> Dictionary:
	return Scenarios.overlap_stats(w, slack)
