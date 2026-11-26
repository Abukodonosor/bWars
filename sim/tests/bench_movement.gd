## Movement benchmark (not part of run_tests.gd):
##   godot --headless --path client -s res://sim/tests/bench_movement.gd [-- units=400 ticks=600]
## Runs movement_scenarios.river_crossing and prints per-tick timings. The
## budget is 400 units at 30 ticks/s with well under 10 ms per tick.
extends SceneTree

const Scenarios = preload("movement_scenarios.gd")
const Fixed = preload("res://sim/fixed.gd")


func _init() -> void:
	var units := 400
	var ticks := 600
	for a in OS.get_cmdline_user_args():
		if a.begins_with("units="):
			units = int(a.get_slice("=", 1))
		elif a.begins_with("ticks="):
			ticks = int(a.get_slice("=", 1))
	var r := run(units, ticks)
	print("movement bench: %d units, %d ticks (sim tick rate %d/s)" % [units, ticks, Fixed.TICK_RATE])
	print("  mean %.2f ms  p95 %.2f ms  max %.2f ms  (max at tick %d)" % [r["mean"], r["p95"], r["max"], r["max_tick"]])
	print("  searches %d  joins %d  cache hits %d  arrived idle %d/%d" % [r["searches"], r["joins"], r["cache_hits"], r["idle"], units])
	print("  first 30 ticks mean %.2f ms (command burst)" % r["burst"])
	quit()


## Returns timing stats in milliseconds plus pathing counters.
static func run(units: int, ticks: int) -> Dictionary:
	var w = Scenarios.river_crossing(units)
	var times: Array[float] = []
	var max_t := 0.0
	var max_tick := 0
	for i in ticks:
		var t0 := Time.get_ticks_usec()
		w.step()
		var dt := (Time.get_ticks_usec() - t0) / 1000.0
		times.append(dt)
		if dt > max_t:
			max_t = dt
			max_tick = i
	var sorted := times.duplicate()
	sorted.sort()
	var sum := 0.0
	for t in times:
		sum += t
	var burst := 0.0
	for i in mini(30, ticks):
		burst += times[i]
	var idle := 0
	for e in w.entities():
		if e.is_unit() and e.order == 0:
			idle += 1
	return {"mean": sum / ticks, "p95": sorted[int(ticks * 0.95)], "max": max_t, "max_tick": max_tick,
		"burst": burst / mini(30, ticks), "searches": w.nav.searches, "joins": w.nav.joins,
		"cache_hits": w.nav.cache_hits, "idle": idle, "world": w}
