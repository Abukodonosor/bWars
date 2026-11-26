## Demo / Sandbox end to end, headless: the arena starts as a sandbox with
## the panel, every panel control reaches the sim (as debug Commands) or the
## game switches, a snapshot saves, the tour plays in the real scene, and a
## normal match has neither. Controls are driven through the panel's own
## methods (no real window input).
##   godot --headless --path client -s res://tests/sandbox_flow_test.gd
extends SceneTree

const Driver = preload("scenario_driver.gd")
const Entity = preload("res://sim/entity.gd")
const Fixed = preload("res://sim/fixed.gd")
const TestRunner = preload("res://sim/tests/test_runner.gd")

var d: Driver
var failures: Array[String] = []
var _errors: TestRunner.ErrorCounter


func _init() -> void:
	_errors = TestRunner.ErrorCounter.new()
	OS.add_logger(_errors)
	_run.call_deferred()
	create_timer(180.0).timeout.connect(func() -> void:
		print("TIMEOUT: sandbox flow did not finish")
		quit(1))


func check(cond: bool, msg: String) -> void:
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond:
		failures.append(msg)


func _run() -> void:
	await _arena()
	await _tour()
	await _normal_match()
	check(_errors.count == 0, "no script errors during the run (%s)" % _errors.last)
	print("%d failed" % failures.size())
	quit(0 if failures.is_empty() else 1)


func _arena() -> void:
	d = Driver.new(self)
	await d.start(PackedStringArray(["--arena"]))
	var g := d.game
	var w = g.world
	check(w.sandbox, "arena world is a sandbox")
	check(g.map != null and g.map.id == "demo_arena", "demo arena map loaded")
	var p = g.sandbox_panel
	check(p != null and not p.visible, "panel exists, hidden")
	g._handle_key(_key(KEY_D, true, true))
	check(p.visible, "Ctrl+Shift+D opens it")
	check(p.entries.size() >= w.data.units.size() + w.data.buildings.size(), "every unit, hero and building listed")
	p.search.text = "queen"
	p.refresh_list()
	check(p._shown.any(func(e: Dictionary) -> bool: return e["id"] == "hero_queen_ant"), "search finds the Queen")
	check(p.select_id("hero_queen_ant") and p.picked_id() == "hero_queen_ant", "Queen picked")
	p.owner_pick.select(0)
	p.count_spin.value = 1
	p.spawn_at(Vector2(40, 40))
	await d.sim_ticks(2)
	var queen: Entity = d.first_of_kind(0, Entity.Kind.UNIT, "hero_queen_ant")
	check(queen != null, "queen spawned at the point")
	g.selection.click(queen, false)
	p.set_hero_level(5)
	p.give_skill_points(2)
	await d.sim_ticks(2)
	var r = w.heroes.record_of(queen)
	check(r != null and r.level == 5 and r.points == 7, "level 5 and 2 more points (%s)" % [[r.level, r.points] if r else null])
	p.set_god(true)
	await d.sim_ticks(1)
	check(w.debug.god.has(queen.id), "god mode on the selection")
	# Species filter: red ants list their own nest, yellow ants do not.
	var red := -1
	for i in p._filters.size():
		if p._filters[i][2] == "red_ants":
			red = i
	var red_ids: Array = p.filtered("", red).map(func(e: Dictionary) -> String: return e["id"])
	check(red_ids.has("red_ember_nest") and not red_ids.has("yellow_runner") and not red_ids.has("spider_nest"),
		"species filter")
	p.select_id("spider_widow")
	p.owner_pick.select(1)
	p.count_spin.value = 3
	p.spawn_at(Vector2(46, 40))
	p.add_resources()
	p.set_unlimited(true)
	p.set_instant_build(true)
	p.set_instant_mutation(true)
	p.set_passive(true)
	await d.sim_ticks(2)
	check(d.ids_of(1, "spider_widow").size() == 3, "three enemy widows")
	check(w.players[0]["minerals"] >= 99_999, "unlimited resources")
	check(w.debug.instant_build and w.debug.instant_mutation and w.debug.passive.has(1), "cheat switches on")
	p.set_ai(false)
	check(not g.ai_enabled, "enemy AI off")
	p.set_speed(4)
	check(g.speed_mult == 4, "x4 speed")
	p.set_paused(true)
	var t: int = w.tick
	g._process(1.0)
	check(w.tick == t, "paused sim does not advance")
	p.step_once()
	check(w.tick == t + 1, "step advances one tick")
	p.set_paused(false)
	p.set_speed(1)
	var ovl: bool = g.collision_overlay.visible
	p.toggle_collision()
	check(g.collision_overlay.visible != ovl, "collision toggle")
	check(p.fog_button.disabled == not p.fog_available(), "fog button follows the fog system")
	g.selection.click(w.get_entity(d.ids_of(1, "spider_widow")[0]), false)
	p.kill_selected()
	await d.sim_ticks(2)
	check(d.ids_of(1, "spider_widow").size() == 2, "kill selected")
	p.heal_all()
	p.clear_enemy()
	await d.sim_ticks(2)
	var enemy := 0
	for e in w.entities():
		if e.owner == 1:
			enemy += 1
	check(enemy == 0 and not w.game_over, "enemy cleared, arena goes on")
	var path := OS.get_user_data_dir().path_join("sandbox_flow_snapshot.json")
	check(p.save_snapshot(path) == OK and FileAccess.file_exists(path), "snapshot saved")
	var snap: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	check(int(snap["tick"]) == w.tick and not snap["log"].is_empty(), "snapshot holds the command log")
	DirAccess.remove_absolute(path)
	g.queue_free()
	await d.frames(2)


func _tour() -> void:
	d = Driver.new(self)
	await d.start(PackedStringArray(["--tour"]))
	var g := d.game
	check(g.tour_player != null and g.sandbox_panel == null, "tour runs without the panel")
	check(g.ai == null, "no AI during the tour")
	await d.sim_ticks(40)
	await d.frames(2)
	check(not g.tour_player.caption.text.is_empty(), "caption shown")
	check(g.tour_player.tour.errors.is_empty(), "no rejected tour commands")
	g.queue_free()
	await d.frames(2)


func _normal_match() -> void:
	d = Driver.new(self)
	var twin := ProjectSettings.globalize_path("res://").path_join("../maps/twin_hollows.json").simplify_path()
	await d.start(PackedStringArray(["--map=" + twin, "--no-ai"]))
	var g := d.game
	check(not g.world.sandbox and g.world.debug == null, "a normal match is not a sandbox")
	check(g.sandbox_panel == null and g.tour_player == null, "no sandbox UI")
	check(not g._handle_key(_key(KEY_D, true, true)) or g.sandbox_panel == null, "Ctrl+Shift+D does nothing")
	g.queue_free()
	await d.frames(2)


static func _key(code: Key, ctrl: bool, shift: bool) -> InputEventKey:
	var k := InputEventKey.new()
	k.physical_keycode = code
	k.keycode = code
	k.ctrl_pressed = ctrl
	k.shift_pressed = shift
	k.pressed = true
	return k
