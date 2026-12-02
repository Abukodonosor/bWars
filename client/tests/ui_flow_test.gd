## End-to-end controls test: drives the real main scene with synthetic mouse
## and keyboard events and checks the sim received the right orders.
##   godot --headless --path client -s res://tests/ui_flow_test.gd
## Exits 0 on success, 1 on any failed check.
extends "ui_flow_steps.gd"


func _init() -> void:
	_errors = TestRunner.ErrorCounter.new()
	OS.add_logger(_errors)
	_run.call_deferred()
	# Watchdog: a broken await chain must fail the run, not hang CI.
	create_timer(120.0).timeout.connect(func() -> void:
		print("TIMEOUT: UI flow did not finish")
		quit(1))


func _run() -> void:
	d = Driver.new(self)
	await d.start()
	var g := d.game
	var w = g.world
	var workers := d.ids_of(0, "ant_worker")
	check(workers.size() == 5, "match starts with 5 workers (got %d)" % workers.size())
	await _flow_camera_and_orders(g, w, workers)
	var hive: Entity = await _flow_select_mutate_build(g, w, workers)
	await _flow_coop_build(g, w)
	await _flow_train_to_victory(g, w, hive)

	check(_errors.count == 0, "no script errors during the run (%s)" % _errors.last)
	print("\n%d checks, %d failed" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)


## Cooperative build with a full crew, then a lone builder told it needs more.
func _flow_coop_build(g: Node3D, w) -> void:
	# --- Cooperative build: select several workers, B, place: all go ---
	var forge_def = w.data.buildings["ant_chitin_forge"]
	w.add_resources(0, {"minerals": 1000, "food": 1000})
	var crew_ids: Array[int] = []
	for i in forge_def.workers_max + 2:
		crew_ids.append(w.spawn_unit("ant_worker", 0, Vector2i(int((g.BASES[0].x + 4 + i) * 1000), int((g.BASES[0].y + 4) * 1000))).id)
	var spare: int = crew_ids.pop_back()
	g.selection.box(d.entities(crew_ids), false)
	await d.frames(1)
	await d.key(KEY_B)
	await d.key(OS.find_keycode_from_string(_hotkey_of(g, "build", "ant_chitin_forge")))
	check(g.placing == "ant_chitin_forge", "B, C: placing a Chitin Forge (needs %d workers)" % forge_def.workers_required)
	var forge_site := _free_site(g, "ant_chitin_forge", Vector3(g.BASES[0].x + 12, 0, g.BASES[0].y + 6))
	await d.click(d.screen_of_ground(forge_site))
	await d.sim_ticks(1)
	var going := crew_ids.filter(func(id: int) -> bool: return w.get_entity(id).order == Entity.Order.BUILD)
	check(going.size() == mini(crew_ids.size(), forge_def.workers_max),
		"every selected worker goes, up to the crew limit (%d of %d selected, max %d)" % [going.size(), crew_ids.size(), forge_def.workers_max])
	var site_e: Entity = null
	var site_pos := Vector2i(int(roundf(forge_site.x * 1000)), int(roundf(forge_site.z * 1000)))
	for i in 600:
		g._step_sim()
		site_e = _site_near(w, "ant_chitin_forge", site_pos)
		if site_e != null:
			break
	check(site_e != null and site_e.constructing, "the foundation is laid")
	if site_e != null:
		var crew: Dictionary = g.hud.health_bars.crew_text(w, site_e)
		check(crew["assigned"] >= forge_def.workers_required and not crew["short"],
			"the site shows its crew (%s)" % crew["text"])
		var done := false
		for i in 8000:
			g._step_sim()
			if not site_e.constructing:
				done = true
				break
		check(done, "the crew finishes the Chitin Forge")
	# One worker alone: the site says it needs another.
	var lone: int = spare
	g.selection.click(w.get_entity(lone), false)
	await d.frames(1)
	await d.key(KEY_B)
	await d.key(OS.find_keycode_from_string(_hotkey_of(g, "build", "ant_chitin_forge")))
	var lone_site := _free_site(g, "ant_chitin_forge", Vector3(g.BASES[0].x - 12, 0, g.BASES[0].y + 6))
	await d.click(d.screen_of_ground(lone_site))
	await d.sim_ticks(1)
	check(g.hud.last_message().contains("needs %d workers (1 assigned)" % forge_def.workers_required),
		"a lone builder is told the site needs more ('%s')" % g.hud.last_message())
	var lone_e: Entity = null
	for i in 600:
		g._step_sim()
		lone_e = _site_near(w, "ant_chitin_forge", Vector2i(int(roundf(lone_site.x * 1000)), int(roundf(lone_site.z * 1000))))
		if lone_e != null:
			break
	if lone_e != null:
		var lc: Dictionary = g.hud.health_bars.crew_text(w, lone_e)
		check(lc["short"] and lc["text"] == "Needs %d workers (1 assigned)" % forge_def.workers_required,
			"the site reads '%s'" % lc["text"])
		g.selection.click(lone_e, false)
		await d.frames(2)
		check(g.hud.selection_panel._status.text.begins_with("Needs %d workers (1 assigned)" % forge_def.workers_required),
			"and its panel says so (%s)" % g.hud.selection_panel._status.text)
	else:
		check(false, "the lone builder lays a foundation")
	await d.key(KEY_ESCAPE)
	# Leave supply as the rest of the flow expects.
	for id in crew_ids + ([spare] as Array[int]):
		if w.get_entity(id) != null:
			w.get_entity(id).alive = false
	await d.sim_ticks(1)


## Training with a rally, refused actions, gather, hold/stop, combat and victory.
func _flow_train_to_victory(g: Node3D, w, hive: Entity) -> void:
	# --- Train from the hive, rallied onto a food node ---
	await d.click(d.screen_of(hive.id))
	var rally_food: Entity = d.first_of_kind(-1, Entity.Kind.RESOURCE, "food_node")
	g._smart_command(rally_food, Vector3(rally_food.position.x / 1000.0, 0, rally_food.position.y / 1000.0))
	await d.sim_ticks(1)
	check(hive.rally_queue.size() == 1 and hive.rally_queue[0].target_id == rally_food.id,
		"right-click with the hive selected sets a gather rally on the food")
	var train_btn: Variant = d.card_slot("train", "ant_worker")
	check(train_btn != null, "selecting the hive shows Train Worker")
	if train_btn != null:
		await d.click(train_btn)
	await d.sim_ticks(1)
	check(hive.production.size() == 1, "clicking Train queues a worker")
	var before_workers := d.ids_of(0, "ant_worker")
	for i in 3000:
		g._step_sim()
		if d.ids_of(0, "ant_worker").size() > before_workers.size():
			break
	await d.sim_ticks(2)
	var fresh := d.ids_of(0, "ant_worker").filter(func(id: int) -> bool: return not before_workers.has(id))
	check(fresh.size() == 1 and w.get_entity(fresh[0]).order == Entity.Order.GATHER,
		"the trained worker goes straight to gathering at the rally")

	# --- Refused actions say why, in red ---
	# (Selection by click is covered above; workers may be off screen now.)
	g.selection.click(w.get_entity(before_workers[0]), false)
	await d.frames(1)
	var saved_minerals: int = w.players[0]["minerals"]
	w.players[0]["minerals"] = 0
	g.hud.command_card.refresh()
	await d.key(KEY_T)
	await d.key(OS.find_keycode_from_string(_hotkey_of(g, "mutate", "mut_ant_worker_to_soldier")))
	check(g.hud.last_message() == "Not enough minerals", "an unaffordable mutation says 'Not enough minerals' (%s)" % g.hud.last_message())
	var col: Color = g.hud.message_label.get_theme_color("font_color")
	check(col.r > 0.9 and col.g < 0.5, "... in red")
	check(g.targeting.is_empty(), "and does not arm targeting")
	w.players[0]["minerals"] = saved_minerals
	await d.key(KEY_ESCAPE)

	# --- Gather via hotkey + target click ---
	var w3 := d.ids_of(0, "ant_worker")[1]
	await d.click(d.screen_of(w3))
	await d.key(KEY_G)
	check(g.targeting == "gather", "G arms gather targeting")
	var food: Entity = d.first_of_kind(-1, Entity.Kind.RESOURCE, "food_node")
	g.camera_rig.focus(Vector3(food.position.x / 1000.0, 0, food.position.y / 1000.0 + 6))
	await d.frames(3)
	await d.click(d.screen_of(food.id))
	await d.sim_ticks(1)
	check(w.get_entity(w3).order == Entity.Order.GATHER, "clicking a food node starts gathering")

	# --- Hold and stop via hotkeys ---
	await d.key(KEY_H)
	await d.sim_ticks(1)
	check(w.get_entity(w3).order == Entity.Order.HOLD, "H holds position")
	await d.key(KEY_S)
	await d.sim_ticks(1)
	check(w.get_entity(w3).order == Entity.Order.IDLE, "S stops the unit")

	# --- Combat: right-click an enemy attacks; razing their base wins ---
	var army: Array[int] = []
	var enemy_base := Vector3(g.BASES[1].x, 0, g.BASES[1].y)
	# Big enough to outlast the spiderlings' defence (balance changes over
	# time; this checks the win condition, not the fight).
	for i in 24:
		army.append(w.spawn_unit("ant_soldier", 0, Vector2i(int((enemy_base.x - 12 + i) * 1000), int((enemy_base.z + 8 + i % 3) * 1000))).id)
	g.camera_rig.focus(enemy_base + Vector3(0, 0, 4))
	await d.frames(3)
	g.selection.box(d.entities(army), false)
	var enemy_hive: Entity = d.first_of_kind(1, Entity.Kind.BUILDING, "spider_nest")
	if enemy_hive == null:
		enemy_hive = d.first_of_kind(1, Entity.Kind.BUILDING)
	await d.key(KEY_A)
	check(g.targeting == "attack", "A arms attack targeting")
	await d.click(d.screen_of(enemy_hive.id) + Vector2(0, -20))
	await d.sim_ticks(1)
	check(army.all(func(id: int) -> bool: return w.get_entity(id).order == Entity.Order.ATTACK and w.get_entity(id).attack_target == enemy_hive.id),
		"A + left-click on the enemy building's body attacks it")
	check(_has_marker(g, true), "attacks flash a red ring")
	await d.key(KEY_S)
	await d.click(d.screen_of(enemy_hive.id), MOUSE_BUTTON_RIGHT)
	await d.sim_ticks(1)
	check(army.all(func(id: int) -> bool: return w.get_entity(id).order == Entity.Order.ATTACK),
		"right-click on an enemy building orders an attack")
	var path := OrderPaths.waypoints(w, w.get_entity(army[0]))
	check(path.size() == 2 and path[1]["kind"] == "attack", "attack path is drawn as an attack (red) segment")
	for b in w.entities().filter(func(e: Entity) -> bool: return e.owner == 1 and e.kind == Entity.Kind.BUILDING):
		for c in g.Orders.smart(w, 0, army, b, b.position, true):
			w.issue(c)
	for i in 30000:
		g._step_sim()
		if w.game_over:
			break
	await d.frames(3)
	check(w.game_over and w.winner == 0, "destroying every enemy building wins the match")
	check(g.hud.end_screen.visible and g.hud.end_screen._title.text == "VICTORY", "Victory screen is shown")
	check(g.stats["razed"] >= 1, "end screen counts razed buildings (%d)" % g.stats["razed"])
	g.hud.end_screen.announce.skip()   # the 2 s GAME OVER announcement
	await d.frames(2)
	var keep: Button = g.hud.end_screen.find_child("KeepWatching", true, false)
	await d.click(keep.get_global_rect().get_center())
	check(not g.hud.end_screen.visible, "Keep watching closes the end screen")
