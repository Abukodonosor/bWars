## Idle-worker button (headless, pushed input): count, cycling with the
## camera following, select all, F8, hidden at zero, a throttled notice
## with a minimap ping when a worker finishes.
##   godot --headless --path client -s res://tests/idle_workers_flow_test.gd
extends SceneTree

const Driver = preload("scenario_driver.gd")
const Entity = preload("res://sim/entity.gd")

var d: Driver
var failures: Array[String] = []
var checks := 0


func _init() -> void:
	_run.call_deferred()
	create_timer(120.0, true, false, true).timeout.connect(func() -> void:
		print("TIMEOUT")
		quit(1))


func check(cond: bool, msg: String) -> void:
	checks += 1
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond:
		failures.append(msg)


func _run() -> void:
	d = Driver.new(self)
	await d.start()
	Engine.time_scale = 0.0
	var g := d.game
	var w = g.world
	var btn: Control = g.hud.idle_button
	var workers := d.ids_of(0, "ant_worker")
	workers.sort()
	g._update_idle_workers()
	await d.frames(1)
	check(btn.visible and btn.count == workers.size(), "button shows %d idle workers" % btn.count)
	var hero_av: Rect2 = g.hud.hero_panel.get_global_rect()
	check(btn.get_global_rect().position.x < 20 and btn.get_global_rect().position.y >= hero_av.end.y - 1,
		"on the left edge, below the hero avatars")
	check(btn._make_custom_tooltip("").get_child(0).get_child(0).text.contains("Idle workers: %d" % workers.size()), "tooltip counts them")

	await d.click(btn.get_global_rect().get_center())
	check(g.selection.ids == ([workers[0]] as Array[int]), "click: the first idle worker")
	var p: Vector3 = g._ground_under(w.get_entity(workers[0]))
	check(Vector2(g.camera_rig.position.x, g.camera_rig.position.z).distance_to(Vector2(p.x, p.z)) < 12.0, "camera follows")
	await d.frames(10)
	await d.click(btn.get_global_rect().get_center())
	check(g.selection.ids == ([workers[1]] as Array[int]), "click again: the next one")
	await d.click(btn.get_global_rect().get_center(), MOUSE_BUTTON_LEFT, true)
	check(g.selection.ids.size() == workers.size(), "Shift+click: all idle workers")
	g.selection.clear()
	g._idle_key_time = -1.0
	await d.key(KEY_F8)
	check(g.selection.ids.size() == 1, "F8: the next idle worker")
	await d.key(KEY_F8)
	check(g.selection.ids.size() == workers.size(), "F8 twice quickly: all of them")

	# All busy: the button hides.
	var node: Entity = d.first_of_kind(-1, Entity.Kind.RESOURCE)
	w.issue(g.Command.gather(w.tick, 0, workers, node.id))
	await d.sim_ticks(1)
	g._update_idle_workers()
	check(not btn.visible and btn.count == 0, "nobody idle: the button hides")

	# One stops: a notice and a ping, then quiet for a while.
	var pings: int = g.hud.minimap.ping_count()
	w.issue(g.Command.stop(w.tick, 0, [workers[2]] as Array[int]))
	await d.sim_ticks(1)
	g._update_idle_workers()
	check(g.hud.last_message() == "Worker idle" and g.hud.minimap.ping_count() > pings, "'Worker idle' with a minimap ping")
	check(btn.visible and btn.count == 1, "the button is back with 1")
	g.hud.show_message("x", 0.1)
	w.issue(g.Command.stop(w.tick, 0, [workers[3]] as Array[int]))
	await d.sim_ticks(1)
	g._update_idle_workers()
	check(g.hud.last_message() != "Worker idle", "a second one right after stays quiet (throttled)")

	print("\n%d checks, %d failed" % [checks, failures.size()])
	Engine.time_scale = 1.0
	quit(0 if failures.is_empty() else 1)
