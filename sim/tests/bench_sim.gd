## Sim benchmark over several scenes (not part of run_tests.gd):
##   godot --headless --path client -s res://sim/tests/bench_sim.gd [-- units=400 ticks=400 scene=all]
## Scenes (movement_scenarios.gd): move (armies crossing a river with
## formation moves), battle (two armies attack-moving into each other),
## economy (workers gathering + idle armies scanning), idle, and war
## (shipped data: heroes, projectiles, abilities, ants vs spiders).
## Prints wall-clock mean / p95 / max milliseconds per sim tick, and CPU
## milliseconds per tick (process CPU time from /proc on Linux, which other
## busy processes on the machine do not inflate; -1 elsewhere).
extends SceneTree

const Scenarios = preload("movement_scenarios.gd")
const Fixed = preload("res://sim/fixed.gd")

const SCENES := ["move", "battle", "economy", "idle", "war"]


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
		print("  %-8s mean %6.2f ms  p95 %6.2f ms  max %6.2f ms  cpu %6.2f ms  (alive at end %d, projectiles %d, casts %d)" % [scene, r["mean"], r["p95"], r["max"], r["cpu"], r["alive"], r["projectiles"], r["casts"]])
	quit()


static func make(scene: String, units: int):
	match scene:
		"battle":
			return Scenarios.battle(units)
		"economy":
			return Scenarios.economy(units)
		"idle":
			return Scenarios.idle(units)
		"war":
			return Scenarios.war(units)
	return Scenarios.river_crossing(units)


static func run(scene: String, units: int, ticks: int) -> Dictionary:
	var w = make(scene, units)
	var cpu0 := _cpu_seconds()
	var times := PackedFloat64Array()
	var projectiles := 0
	var casts := 0
	for i in ticks:
		var t0 := Time.get_ticks_usec()
		w.step()
		times.append((Time.get_ticks_usec() - t0) / 1000.0)
		for ev: Dictionary in w.events:
			if ev["type"] == "projectile_spawned":
				projectiles += 1
			elif ev["type"] == "ability_cast":
				casts += 1
	var cpu1 := _cpu_seconds()
	var sorted := times.duplicate()
	sorted.sort()
	var sum := 0.0
	for t in times:
		sum += t
	var alive := 0
	for e in w.entities():
		if e.is_unit():
			alive += 1
	var cpu := (cpu1 - cpu0) * 1000.0 / ticks if cpu0 >= 0.0 else -1.0
	return {"projectiles": projectiles, "casts": casts, "cpu": cpu, "mean": sum / ticks, "p95": sorted[int(ticks * 0.95)], "max": sorted[ticks - 1], "alive": alive, "world": w}


## User + system CPU seconds of this process (Linux /proc), or -1.
static func _cpu_seconds() -> float:
	var f := FileAccess.open("/proc/self/stat", FileAccess.READ)
	if f == null:
		return -1.0
	# /proc files report length 0, so read a line rather than the "whole file".
	var parts := f.get_line().split(") ", true, 1)
	if parts.size() < 2:
		return -1.0
	var fields := parts[1].split(" ")
	# After "(comm) ": state is field 3, utime 14, stime 15 (1-based).
	return (int(fields[11]) + int(fields[12])) / 100.0
