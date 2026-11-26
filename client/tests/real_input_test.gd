## Windowed end-to-end test with real input. Opens the start menu, clicks
## Start, and plays the real map match the way a person would: every action
## is an OS-style mouse/key event (see real_input.gd) aimed at screen spots
## computed from world positions. Asserts the *outcome in the sim* (units
## arrived, resources went up, a building stands, a soldier came out of the
## forge, the enemy took damage), not just that an order was queued.
##
##   godot --headless --path client -s res://tests/real_input_test.gd   (CI, no window)
##   godot --path client -s res://tests/real_input_test.gd   (at the machine: real window + screenshots)
##   BUGWARS_WINDOW=2400x1350 godot --path client ...   (scaled window: stretch transform)
## Windowed runs grab the desktop mouse/keyboard; screenshots go to /tmp/bugwars.
## Exits 0 when every check passes, 1 otherwise.
extends SceneTree

const RealInput = preload("real_input.gd")
const Entity = preload("res://sim/entity.gd")
const TestRunner = preload("res://sim/tests/test_runner.gd")

var d: RealInput
var g: Node
var failures: Array[String] = []
var checks := 0


func _init() -> void:
	_run.call_deferred()
	create_timer(300.0, true, false, true).timeout.connect(func() -> void:
		print("TIMEOUT: real input test did not finish")
		_finish(1))


func check(cond: bool, msg: String) -> void:
	checks += 1
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond:
		failures.append(msg)
		if d != null and d.game != null:
			print("        selection %s targeting '%s' placing '%s' page %s foreign %s" % [d.game.selection.ids,
				d.game.targeting, d.game.placing, d.game.hud.command_card.page(), d.foreign_events])


func _finish(code: int) -> void:
	Engine.time_scale = 1.0
	# Leave the match cleanly (tweens, threads) before quitting.
	if current_scene != null:
		current_scene.queue_free()
	await process_frame
	await process_frame
	quit(code)


func _run() -> void:
	d = RealInput.new(self)
	if OS.has_environment("BUGWARS_WINDOW"):
		var s := OS.get_environment("BUGWARS_WINDOW").split("x")
		DisplayServer.window_set_size(Vector2i(int(s[0]), int(s[1])))
		await d.frames(10)
	print("window %s, viewport %s, stretch %s" % [DisplayServer.window_get_size(),
		root.get_visible_rect().size, root.get_final_transform().get_scale()])

	# --- Start menu ---
	change_scene_to_file("res://scenes/start_menu.tscn")
	# Scene changes are deferred and a cold load can take a while.
	await d.wait_until(func() -> bool: return current_scene != null and current_scene.has_method("open_play"), 10.0)
	var menu := current_scene
	check(menu != null and menu.has_method("open_play"), "the main menu opens")
	check(menu.choices["maps"].any(func(m: Dictionary) -> bool: return m["label"] == "Twin Hollows"), "maps/*.json are listed")
	var ids: Array = menu.choices["factions"].map(func(f: Dictionary) -> String: return f["id"]) \
		+ menu.choices["species"].map(func(s: Dictionary) -> String: return s["id"])
	check(ids.has("red_ants") and ids.has("yellow_ants") and ids.has("spiders"),
		"red ants, yellow ants and spiders offered (%s)" % [ids])
	await d.screenshot("01_start_menu")
	await d.click(menu.play_button.get_global_rect().get_center())
	await d.wait_until(func() -> bool: return menu.current != null, 5.0)
	var setup = menu.current
	check(setup != null and setup.start_button.visible, "PLAY opens match setup with START")
	# This walkthrough needs the mutation buildings at start (the old Sandbox box).
	var args: PackedStringArray = setup.match_args()
	args.append("--sandbox")
	menu._launch(args)
	await d.wait_until(func() -> bool: return current_scene != null and current_scene.get("world") != null, 10.0)
	await d.frames(5)
	g = current_scene
	check(g != null and g.get("world") != null, "Start opens the match")
	if g == null or g.get("world") == null:
		_finish(1)
		return
	d.game = g
	var w = g.world
	g.world.set_meta("t", 0)
	process_frame.connect(func() -> void:
		if not is_instance_valid(g):
			return
		for ev in g.world.events:
			if ev["type"] == "rejected" and _rejects.size() < 10:
				_rejects.append(str(ev)))
	check(g.species[0] == "red_ants", "you play the picked species (red ants)")

	# The desktop's real cursor must not move the camera under scripted input.
	g.camera_rig.edge_pan_enabled = false
	var vp := root.get_visible_rect().size
	d.move_mouse(vp / 2.0)
	await d.frames(3)
	var workers := d.ids_of(0, "ant_worker")
	check(workers.size() == 5, "5 workers to start (got %d)" % workers.size())
	check(workers.all(func(id: int) -> bool: return d.on_open_ground(d.screen_of(id))),
		"every worker is on screen above the HUD at the start")
	await d.screenshot("02_match_start")

	# --- Edge scrolling follows the pointer, with no arming move needed ---
	var rig = g.camera_rig
	rig.focus(rig.position)   # stop any glide left from loading
	var rig_start: Vector3 = rig.position
	rig.edge_pan_enabled = true
	rig.focus_source = func() -> bool: return true
	rig.pointer_source = func() -> Vector2: return vp / 2.0
	await d.wait(0.5)
	check(rig.position.distance_to(rig_start) < 0.05, "pointer in the middle: the camera stays (moved %s)" % [rig.position - rig_start])
	rig.pointer_source = func() -> Vector2: return Vector2(vp.x / 2.0, vp.y - 2.0)
	await d.wait(0.5)
	check(rig.position.z > rig_start.z + 1.0, "pointer on the bottom edge scrolls down at once (%.1f)" % (rig.position.z - rig_start.z))
	rig.edge_pan_enabled = false
	rig.focus(rig_start)
	await d.frames(3)

	# --- Box select + right-click move ---
	await d.box_select(workers)
	check(g.selection.ids.size() == 5, "drag box selects all 5 workers (got %d)" % g.selection.ids.size())
	var centre := Vector3.ZERO
	for id in workers:
		centre += d.pos3(id)
	centre /= workers.size()
	var target := d.open_ground_near(centre + Vector3(9, 0, -5))
	await d.right_click(d.screen_of_ground(target.x, target.z))
	check(d.marker_colors().any(func(c: Color) -> bool: return c.g > 0.9 and c.r < 0.5),
		"right-click flashes a green ring")
	check(workers.all(func(id: int) -> bool: return w.get_entity(id).order == Entity.Order.MOVE),
		"right-click on ground orders a move")
	await d.screenshot("03_move_ring")
	var arrived := await d.sim_until(func() -> bool:
		return workers.all(func(id: int) -> bool:
			return Vector2(d.pos3(id).x, d.pos3(id).z).distance_to(Vector2(target.x, target.z)) < 2.5), 8.0)
	var worst := 0.0
	for id in workers:
		worst = maxf(worst, Vector2(d.pos3(id).x, d.pos3(id).z).distance_to(Vector2(target.x, target.z)))
	check(arrived, "all workers walk to the clicked point (farthest %.1f away)" % worst)

	# --- Right-click a mineral node = gather ---
	var minerals: Entity = d.nearest_of(-1, Entity.Kind.RESOURCE, target, "")
	for e in w.entities():
		if e.kind == Entity.Kind.RESOURCE and e.resource_kind == "minerals" \
				and d.pos3(e.id).distance_to(target) < d.pos3(minerals.id).distance_to(target) + 0.01:
			minerals = e
	var minerals_before: int = w.players[0]["minerals"]
	await d.look_at(d.pos3(minerals.id))
	await d.click_entity(minerals.id, MOUSE_BUTTON_RIGHT)
	check(workers.all(func(id: int) -> bool: return w.get_entity(id).order == Entity.Order.GATHER),
		"right-click on a resource node orders gathering (orders %s, picked %s, events %s)" % [
			workers.map(func(id: int) -> int: return w.get_entity(id).order), _picked_at(d.screen_of(minerals.id)), _last_rejects()])
	var earned := await d.sim_until(func() -> bool: return w.players[0]["minerals"] > minerals_before + 20, 40.0)
	check(earned, "gathering raises minerals (%d -> %d)" % [minerals_before, w.players[0]["minerals"]])
	await d.screenshot("04_gathering")

	# --- Hotkeys on one worker: M + click, S, H ---
	# Workers bunch up at the node; whichever one is under the cursor is fine.
	var solo := workers[0]
	await d.click_entity(solo)
	check(g.selection.ids.size() == 1 and w.get_entity(g.selection.ids[0]).type_id == "ant_worker",
		"left-click selects one worker (%s)" % [g.selection.ids])
	if g.selection.ids.size() == 1:
		solo = g.selection.ids[0]
	await d.key(KEY_M)
	check(g.targeting == "move", "M arms move targeting")
	var m_target := d.open_ground_near(d.pos3(solo) + Vector3(-4, 0, 3))
	await d.click(d.screen_of_ground(m_target.x, m_target.z))
	check(w.get_entity(solo).order == Entity.Order.MOVE, "M + left-click orders a move")
	await d.key(KEY_S)
	await d.frames(4)
	check(w.get_entity(solo).order == Entity.Order.IDLE, "S stops")
	await d.key(KEY_H)
	await d.frames(4)
	check(w.get_entity(solo).order == Entity.Order.HOLD, "H holds position")

	# --- B: build a Fungus Garden (the ant house) ---
	await d.key(KEY_B)
	check(g.hud.command_card.page() == "build", "B opens the build menu")
	var house_key := d.card_hotkey("build", "ant_house")
	check(not house_key.is_empty(), "build menu lists the Fungus Garden (hotkey %s)" % house_key)
	await d.key(OS.find_keycode_from_string(house_key))
	check(g.placing == "ant_house", "its hotkey starts placement")
	var site := d.buildable_near(d.pos3(solo) + Vector3(-6, 0, -4), "ant_house")
	await d.move_mouse(d.screen_of_ground(site.x, site.z))
	await d.frames(3)
	await d.screenshot("05_placing_house")
	await d.click(d.screen_of_ground(site.x, site.z))
	check(w.get_entity(solo).order == Entity.Order.BUILD, "clicking open ground sends the worker to build")
	var cap_before: int = w.supply_cap(0)
	var built := await d.sim_until(func() -> bool: return w.supply_cap(0) > cap_before, 60.0)
	check(built, "the house gets built and raises supply (%d -> %d)" % [cap_before, w.supply_cap(0)])
	await d.screenshot("06_house_built")

	# --- Mutation by entering a building ---
	var forge: Entity = d.first_of(0, Entity.Kind.BUILDING, "ant_chitin_forge")
	var mutant := d.ids_of(0, "ant_worker")[1]
	await d.look_at(d.pos3(forge.id).lerp(d.pos3(mutant), 0.5))
	await d.click_entity(mutant)
	check(g.selection.ids.size() == 1 and w.get_entity(g.selection.ids[0]).type_id == "ant_worker",
		"select a second worker")
	if g.selection.ids.size() == 1:
		mutant = g.selection.ids[0]
	await d.click_entity(forge.id, MOUSE_BUTTON_RIGHT, Vector2(0, -25))
	check(w.get_entity(mutant).order == Entity.Order.MUTATE, "right-click on the Chitin Forge (its body, not its foot) sends the worker in")
	var inside := await d.sim_until(func() -> bool: return w.get_entity(mutant) != null and w.get_entity(mutant).hidden, 15.0)
	check(inside, "the worker walks in and disappears")
	check(not w.mutations_in(forge.id).is_empty(), "the forge reports mutation progress (bar over it)")
	await d.wait(2.0)
	await d.screenshot("07_mutating_progress")
	var soldier_out := await d.sim_until(func() -> bool: return not d.ids_of(0, "ant_soldier").is_empty(), 30.0)
	check(soldier_out, "a Soldier Ant comes out")
	var soldiers := d.ids_of(0, "ant_soldier")
	check(soldier_out and g.selection.ids == soldiers, "the selection follows the worker into its new form")

	# --- Card mutation errors in red ---
	var w2 := d.ids_of(0, "ant_worker")[0]
	await d.click_entity(w2)
	await d.key(KEY_T)
	check(g.hud.command_card.page() == "mutate", "T opens the mutation list")
	var beetle_key := d.card_hotkey("mutate", "mut_ant_worker_to_rhino_beetle")
	await d.key(OS.find_keycode_from_string(beetle_key))
	var msg: String = g.hud.last_message()
	check(msg.begins_with("Not enough") or msg.begins_with("Requires"), "an unaffordable mutation says why: '%s'" % msg)
	check(g.hud.message_label.get_theme_color("font_color").r > 0.9 and g.hud.message_label.get_theme_color("font_color").g < 0.5,
		"... in red")
	await d.screenshot("08_error_message")
	await d.key(KEY_ESCAPE)

	# --- Attack: A + minimap click, then right-click an enemy ---
	await d.click_entity(soldiers[0])
	await d.key(KEY_1, false, true)
	var enemy_hq: Entity = d.first_of(1, Entity.Kind.BUILDING, "spider_nest")
	var mm: Control = g.hud.minimap
	await d.key(KEY_A)
	check(g.targeting == "attack", "A arms attack targeting")
	await d.click(mm.get_global_rect().position + mm.to_map(d.pos3(enemy_hq.id)) + Vector2(0, 8))
	check(w.get_entity(soldiers[0]).order == Entity.Order.ATTACK_MOVE, "A + click on the minimap attack-moves")
	check(d.marker_colors().any(func(c: Color) -> bool: return c.r > 0.9 and c.g < 0.5), "attack flashes a red ring")
	# Jump the camera with a real minimap click, recall the soldier, right-click the nest.
	await d.click(mm.get_global_rect().position + mm.to_map(d.pos3(enemy_hq.id)))
	await d.frames(5)
	await d.key(KEY_1)
	check(g.selection.ids == _ids([soldiers[0]]), "group 1 recalls the soldier")
	await d.click_entity(enemy_hq.id, MOUSE_BUTTON_RIGHT, Vector2(0, -20))
	check(w.get_entity(soldiers[0]).order == Entity.Order.ATTACK and w.get_entity(soldiers[0]).attack_target == enemy_hq.id,
		"right-click on the enemy nest orders an attack on it")
	var hp_before: int = enemy_hq.hp
	var hit := await d.sim_until(func() -> bool: return enemy_hq.hp < hp_before or w.get_entity(soldiers[0]) == null, 90.0)
	check(hit and enemy_hq.hp < hp_before, "the soldier reaches the nest and damages it (%d -> %d hp)" % [hp_before, enemy_hq.hp])
	await d.screenshot("09_attack")

	print("%d checks, %d failed" % [checks, failures.size()])
	_finish(0 if failures.is_empty() else 1)


func _picked_at(p: Vector2) -> String:
	var e: Entity = g._entity_at(p)
	return "none" if e == null else "%d %s" % [e.id, e.type_id]


var _rejects: Array[String] = []
func _last_rejects() -> Array[String]:
	return _rejects


func _ids(a: Array) -> Array[int]:
	var out: Array[int] = []
	out.assign(a)
	return out
