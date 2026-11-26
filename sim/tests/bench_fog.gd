## Fog of war benchmark (not part of run_tests.gd):
##   godot --headless --path client -s res://sim/tests/bench_fog.gd [-- units=400 ticks=400]
## Runs the bench_sim scenes with the shroud on and reports the cost of
## vision.update() per tick (mean), plus whole-tick wall time with fog off
## and on (the difference includes the visibility checks in targeting).
extends SceneTree

const Bench = preload("bench_sim.gd")

const SCENES := ["move", "battle", "economy", "war"]


func _init() -> void:
	var units := 400
	var ticks := 400
	for a in OS.get_cmdline_user_args():
		if a.begins_with("units="):
			units = int(a.get_slice("=", 1))
		elif a.begins_with("ticks="):
			ticks = int(a.get_slice("=", 1))
	print("fog bench: %d units, %d ticks per scene" % [units, ticks])
	# Machine speed: a bare loop over 400 objects (about 20 us on an idle
	# desktop); compare runs on a busy machine relative to this.
	var probe: Array = []
	for i in 400:
		probe.append(RefCounted.new())
	var t0 := Time.get_ticks_usec()
	var k := 0
	for r in 100:
		for o in probe:
			k += 1
	print("  calibration: bare 400-object loop %.1f us" % ((Time.get_ticks_usec() - t0) / 100.0))
	for scene: String in SCENES:
		var off := _run(scene, units, ticks, false)
		var on := _run(scene, units, ticks, true)
		print("  %-8s vision.update %5.3f ms/tick   tick off %6.2f ms   tick on %6.2f ms" % [
			scene, on["vision"], off["tick"], on["tick"]])
	quit()


static func _run(scene: String, units: int, ticks: int, fog: bool) -> Dictionary:
	var w = Bench.make(scene, units)
	if fog:
		w.configure_fog({"mode": "normal"})
	w.vision.cost_usec = 0
	w.vision.updates = 0
	var t0 := Time.get_ticks_usec()
	for i in ticks:
		w.step()
	var total := (Time.get_ticks_usec() - t0) / 1000.0
	return {"tick": total / ticks, "vision": w.vision.cost_usec / 1000.0 / maxi(w.vision.updates, 1)}
