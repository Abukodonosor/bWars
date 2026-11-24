## Sim benchmark over several scenes (not part of run_tests.gd):
##   godot --headless --path client -s res://sim/tests/bench_sim.gd [-- units=400 ticks=400 scene=all]
## Scenes (movement_scenarios.gd): move (armies crossing a river with
## formation moves), battle (two armies attack-moving into each other),
## economy (workers gathering + idle armies scanning), idle.
## Prints mean / p95 / max milliseconds per sim tick.
extends SceneTree

const Scenarios = preload("movement_scenarios.gd")
const Fixed = preload("res://sim/fixed.gd")

const SCENES := ["move", "battle", "economy", "idle"]


func _init() -> void:
	var units := 400
	var ticks := 400
	var only := "all"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("units="):
			units = int(a.get_slice("=", 1))
		elif a.begins_with("ticks="):
			ticks = int(a.get_slice("=", 1))
		elif a.begins_with("scene="):
			only = a.get_slice("=", 1)
	print("sim bench: %d units, %d ticks per scene (%d ticks per game second)" % [units, ticks, Fixed.TICK_RATE])
	for scene: String in SCENES:
		if only != "all" and only != scene:
			continue
		var r := run(scene, units, ticks)
		print("  %-8s mean %6.2f ms  p95 %6.2f ms  max %6.2f ms  (alive at end %d)" % [scene, r["mean"], r["p95"], r["max"], r["alive"]])
	quit()


static func make(scene: String, units: int):
	match scene:
		"battle":
			return Scenarios.battle(units)
		"economy":
			return Scenarios.economy(units)
		"idle":
			return Scenarios.idle(units)
	return Scenarios.river_crossing(units)


static func run(scene: String, units: int, ticks: int) -> Dictionary:
	var w = make(scene, units)
	var times := PackedFloat64Array()
	for i in ticks:
		var t0 := Time.get_ticks_usec()
		w.step()
		times.append((Time.get_ticks_usec() - t0) / 1000.0)
	var sorted := times.duplicate()
	sorted.sort()
	var sum := 0.0
	for t in times:
		sum += t
	var alive := 0
	for e in w.entities():
		if e.is_unit():
			alive += 1
	return {"mean": sum / ticks, "p95": sorted[int(ticks * 0.95)], "max": sorted[ticks - 1], "alive": alive, "world": w}
