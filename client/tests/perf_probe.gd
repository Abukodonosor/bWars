## Frame-time probe: a big brawl (both armies) in the real renderer.
##   [BUGWARS_QUALITY=low] godot --path client -s res://tests/perf_probe.gd [-- <units per side>]
## Prints average/worst frame ms over a few seconds. Needs a display.
extends SceneTree

const Driver = preload("scenario_driver.gd")
const Entity = preload("res://sim/entity.gd")


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var n := 60
	if not OS.get_cmdline_user_args().is_empty():
		n = int(OS.get_cmdline_user_args()[0])
	var d := Driver.new(self)
	var map_path := ProjectSettings.globalize_path("res://").path_join("../maps/twin_hollows.json").simplify_path()
	await d.start(PackedStringArray(["--map=" + map_path, "--you=ants", "--ai=spiders", "--sandbox", "--seed=3", "--no-ai"]))
	var g := d.game
	var w = g.world
	var hive: Entity = d.first_of_kind(0, Entity.Kind.BUILDING, "ant_hive")
	var c := Vector2(hive.position) / 1000.0 + Vector2(0, 16)
	var a: Array[int] = []
	var b: Array[int] = []
	for i in n:
		var x := c.x - 10 + (i % 20)
		a.append(w.spawn_unit(["ant_soldier", "ant_worker", "ant_spitter"][i % 3], 0, Vector2i(int(x * 1000), int((c.y + 4 + i / 20) * 1000))).id)
		b.append(w.spawn_unit(["spider_spiderling", "spider_trapdoor"][i % 2], 1, Vector2i(int(x * 1000), int((c.y - 4 - i / 20) * 1000))).id)
	g.camera_rig.focus(Vector3(c.x, 0, c.y + 2))
	for cmd in g.Orders.attack_move(w, 0, a, Vector2i(int(c.x * 1000), int((c.y - 10) * 1000))):
		w.issue(cmd)
	for cmd in g.Orders.attack_move(w, 1, b, Vector2i(int(c.x * 1000), int((c.y + 10) * 1000))):
		w.issue(cmd)
	await d.frames(60)
	var proc := 0.0
	var draws := 0.0
	var prims := 0.0
	var times: Array[float] = []
	var last := Time.get_ticks_usec()
	for i in 240:
		await process_frame
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		last = now
	times.sort()
	var avg := 0.0
	for t in times:
		avg += t
	avg /= times.size()
	print("perf: process %.2f ms, draw calls %d, primitives %dk" % [proc / 240.0, int(draws / 240.0), int(prims / 240.0 / 1000.0)])
	print("perf: %d units, avg %.2f ms (%.0f fps), p95 %.2f ms, worst %.2f ms, quality %s" % [n * 2, avg, 1000.0 / avg,
		times[int(times.size() * 0.95)], times[-1], OS.get_environment("BUGWARS_QUALITY")])
	quit(0)
