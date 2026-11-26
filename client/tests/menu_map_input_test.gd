## Headless end-to-end of what a player does first: start menu -> Start ->
## real map match (Twin Hollows, Red Ants vs Spiders AI, no sandbox) ->
## box-select the workers -> right-click ground -> they arrive -> right-click
## minerals -> minerals rise. Input goes through Viewport.push_input (GUI ->
## _input -> _unhandled_input -> camera picking), the same path a mouse
## takes once the OS delivers it, without opening a window.
##   godot --headless --path client -s res://tests/menu_map_input_test.gd
## Exits 0 on success, 1 on any failed check.
extends SceneTree

const Driver = preload("scenario_driver.gd")
const Entity = preload("res://sim/entity.gd")
const TestRunner = preload("res://sim/tests/test_runner.gd")
const Settings = preload("res://scripts/settings.gd")

var d: Driver
var failures: Array[String] = []
var checks := 0
var _errors: TestRunner.ErrorCounter


func _init() -> void:
	_errors = TestRunner.ErrorCounter.new()
	OS.add_logger(_errors)
	_run.call_deferred()
	create_timer(120.0).timeout.connect(func() -> void:
		print("TIMEOUT: menu/map input test did not finish")
		quit(1))


func check(cond: bool, msg: String) -> void:
	checks += 1
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond:
		failures.append(msg)


func _run() -> void:
	d = Driver.new(self)
	# Never touch the player's own settings file.
	Settings.path = "user://test_menu_settings.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
	change_scene_to_file("res://scenes/start_menu.tscn")
	await _until(func() -> bool: return current_scene != null and current_scene.has_method("open_play"), 300)
	var menu := current_scene
	check(menu != null and menu.has_method("open_play"), "the project opens on the main menu")
	check(menu.choices["maps"].any(func(m: Dictionary) -> bool: return m["label"] == "Twin Hollows"), "maps/*.json are listed")
	var ids: Array = menu.choices["species"].map(func(s: Dictionary) -> String: return s["id"]) \
		+ menu.choices["factions"].map(func(f: Dictionary) -> String: return f["id"])
	check(ids.has("red_ants") and ids.has("yellow_ants") and ids.has("spiders"), "red ants, yellow ants and spiders offered")
	# --- Options: edge scrolling on/off and speed, saved to settings.cfg ---
	menu.open_options()
	var opt = menu.current
	opt.show_tab("Game")
	await d.frames(2)
	check(opt.edge_check.button_pressed, "edge scrolling is on by default")
	await d.click(opt.edge_check.get_global_rect().get_center())
	check(not Settings.load_settings().edge_scroll, "unticking Edge scrolling saves it")
	await d.click(opt.edge_check.get_global_rect().get_center())
	opt.edge_speed_slider.value = 1.75
	check(Settings.load_settings().edge_scroll and is_equal_approx(Settings.load_settings().edge_speed, 1.75),
		"ticking it again and moving the speed slider saves both")
	check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "the mouse is free in the menu")
	menu.close_screen()
	await d.frames(2)
	await d.click(menu.play_button.get_global_rect().get_center())
	await _until(func() -> bool: return menu.current != null, 60)
	var setup = menu.current
	var args := Array(setup.match_args())
	check(args.has("--you=red_ants") and args.has("--difficulty=medium"), "defaults: Red Ants, Normal bot (%s)" % [args])
	await d.click(setup.start_button.get_global_rect().get_center())
	await _until(func() -> bool: return current_scene != null and current_scene.get("world") != null, 300)
	var g := current_scene
	check(g != null and g.get("world") != null, "clicking Start opens the match")
	if g == null or g.get("world") == null:
		_done()
		return
	d.game = g
	check(g.camera_rig.edge_pan_enabled and is_equal_approx(g.camera_rig.edge_speed, 1.75), "the match uses the saved edge settings")
	g.camera_rig.edge_pan_enabled = false
	await d.frames(3)
	var w = g.world
	check(g.map != null and g.ai != null, "a real map match with the AI running")
	check(g.species[0] == "red_ants", "playing the picked species")

	var workers := d.ids_of(0, "ant_worker")
	var on_screen := workers.filter(func(id: int) -> bool:
		var p := _screen(id)
		return root.get_visible_rect().grow(-10).has_point(p) and not g.hud.is_over_hud(p))
	check(on_screen.size() == 5, "all 5 workers start on screen above the HUD (%d)" % on_screen.size())

	var r := Rect2(_screen(workers[0]), Vector2.ZERO)
	for id in workers:
		r = r.expand(_screen(id))
	await d.drag(r.grow(28).position, r.grow(28).end)
	check(g.selection.ids.size() == 5, "drag box selects the 5 workers (%d)" % g.selection.ids.size())

	var centre := Vector3.ZERO
	for id in workers:
		centre += g.views.interpolated_position(id)
	centre /= 5.0
	var target := centre + Vector3(7, 0, -4)
	target.y = g.EntityViews.ground_y(target.x, target.z)
	await d.click(g.camera_rig.camera.unproject_position(target), MOUSE_BUTTON_RIGHT)
	await d.sim_ticks(1)
	check(workers.all(func(id: int) -> bool: return w.get_entity(id).order == Entity.Order.MOVE), "right-click on the map ground moves them")
	await d.sim_ticks(300)
	var worst := 0.0
	for id in workers:
		var p: Vector3 = g.views.interpolated_position(id)
		worst = maxf(worst, Vector2(p.x, p.z).distance_to(Vector2(target.x, target.z)))
	check(worst < 2.5, "every worker arrives at the clicked point (farthest %.1f)" % worst)

	var node: Entity = null
	for e in w.entities():
		if e.kind == Entity.Kind.RESOURCE and e.resource_kind == "minerals":
			if node == null or _dist(e.id, target) < _dist(node.id, target):
				node = e
	g.camera_rig.focus(g.views.interpolated_position(node.id))
	await d.frames(3)
	var before: int = w.players[0]["minerals"]
	await d.click(_screen(node.id) + Vector2(0, -8), MOUSE_BUTTON_RIGHT)
	await d.sim_ticks(1)
	check(workers.all(func(id: int) -> bool: return w.get_entity(id).order == Entity.Order.GATHER), "right-click on minerals gathers")
	await d.sim_ticks(1200)
	check(w.players[0]["minerals"] > before, "minerals go up (%d -> %d)" % [before, w.players[0]["minerals"]])

	await d.click(_screen(workers[0]))
	await d.key(KEY_T)
	var offered: Array = []
	for b in g.hud.command_card.get_children():
		if b.action == "mutate":
			offered.append(b.arg)
	check(not offered.has("mut_ant_worker_to_spitter") and not offered.has("mut_yellow_worker_to_runner")
		and offered.has("mut_red_worker_to_fire_spitter"), "red ants' mutate menu fits the species (%s)" % [offered])
	_done()


func _screen(id: int) -> Vector2:
	return d.game.camera_rig.camera.unproject_position(d.game.views.interpolated_position(id))


func _dist(id: int, p: Vector3) -> float:
	return (d.game.views.interpolated_position(id) as Vector3).distance_to(p)


func _until(cond: Callable, max_frames: int) -> void:
	for i in max_frames:
		if cond.call():
			return
		await process_frame


func _done() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
	check(_errors.count == 0, "no script errors (%s)" % _errors.last)
	print("\n%d checks, %d failed" % [checks, failures.size()])
	OS.remove_logger(_errors)
	if current_scene != null:
		current_scene.queue_free()
	await process_frame
	await process_frame
	quit(0 if failures.is_empty() else 1)
