## Replay contract: same seed + same commands => same state hash.
extends "test_case.gd"

const H = preload("helpers.gd")
const Command = preload("res://sim/command.gd")
const World = preload("res://sim/world.gd")

const TICKS := 900


## Gathering, mutations (whose exit point uses the RNG) and moves for both
## players, with commands landing mid-run.
static func _scenario(seed_value: int) -> World:
	var w := H.make_world(seed_value)
	for p in 2:
		w.add_resources(p, {"food": 300, "minerals": 200})
		var workers := H.ids_of(w, p, "ant_worker")
		var food := H.ids_of(w, -1, "food_node")[p]
		var minerals := H.ids_of(w, -1, "minerals_node")[p]
		var forge := H.first_id(w, p, "chitin_forge")
		w.issue(Command.gather(0, p, [workers[0], workers[1]], food))
		w.issue(Command.gather(5 + p, p, [workers[2]], minerals))
		w.issue(Command.mutate(20, p, workers[3], forge))
		w.issue(Command.mutate(300, p, workers[1], forge))
		w.issue(Command.move(450, p, [workers[0]], H.at(10 + p * 60, -15)))
	return w


func _run(seed_value: int) -> int:
	var w := _scenario(seed_value)
	w.run(TICKS)
	return w.state_hash()


func test_same_seed_same_hash() -> void:
	var a := _run(1234)
	var b := _run(1234)
	check_eq(b, a, "replayed hash")


func test_different_seed_different_hash() -> void:
	check(_run(1234) != _run(99), "seed feeds state (mutation exit points)")


func test_hash_tracks_state() -> void:
	var w := _scenario(1234)
	var h0 := w.state_hash()
	w.run(TICKS)
	check(w.state_hash() != h0, "state changed over the run")
	check(w.count_units(0, "ant_soldier") == 2 and w.count_units(1, "ant_soldier") == 2,
		"scenario actually mutated (p0 %d, p1 %d soldiers)" % [w.count_units(0, "ant_soldier"), w.count_units(1, "ant_soldier")])
	check(w.players[0]["food"] > 0 and w.players[0]["minerals"] > 0, "scenario actually gathered")


func test_lockstep_hashes_match_every_tick() -> void:
	# Two worlds stepped side by side must agree on every tick, not just the end,
	# because lockstep desync checks compare per-tick hashes.
	var a := _scenario(7)
	var b := _scenario(7)
	for i in TICKS:
		a.step()
		b.step()
		if a.state_hash() != b.state_hash():
			check(false, "desync at tick %d" % a.tick)
			return
