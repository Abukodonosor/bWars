## End-to-end controls test: drives the real main scene with synthetic mouse
## and keyboard events and checks the sim received the right orders.
##   godot --headless --path client -s res://tests/ui_flow_test.gd
## Exits 0 on success, 1 on any failed check.
extends SceneTree

const Driver = preload("scenario_driver.gd")
const Entity = preload("res://sim/entity.gd")
const OrderPaths = preload("res://scripts/order_paths.gd")
const TestRunner = preload("res://sim/tests/test_runner.gd")

var d: Driver
var failures: Array[String] = []
var checks := 0
var _errors: TestRunner.ErrorCounter


func _init() -> void:
	_errors = TestRunner.ErrorCounter.new()
	OS.add_logger(_errors)
	_run.call_deferred()
	# Watchdog: a broken await chain must fail the run, not hang CI.
	create_timer(120.0).timeout.connect(func() -> void:
		print("TIMEOUT: UI flow did not finish")
		quit(1))


func check(cond: bool, msg: String) -> void:
	checks += 1
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond:
		failures.append(msg)


func _run() -> void:
	d = Driver.new(self)
	await d.start()
	var g := d.game
	var w = g.world
	var workers := d.ids_of(0, "ant_worker")
	check(workers.size() == 5, "match starts with 5 workers (got %d)" % workers.size())

	# --- Edge scrolling (pointer and focus fed in; no window needed) ---
	var rig = g.camera_rig
	var size: Vector2 = rig.get_viewport().get_visible_rect().size
	var ptr := [size / 2.0]
	var focused := [true]
	rig.pointer_source = func() -> Vector2: return ptr[0]
	rig.focus_source = func() -> bool: return focused[0]
	rig.edge_pan_enabled = true
	ptr[0] = Vector2(size.x * 0.3, size.y - 1)
	check(rig.edge_dir(size).y > 0.9 and rig.edge_dir(size).x == 0.0,
		"pointer on the bottom edge scrolls down with no prior mouse move (%s)" % rig.edge_dir(size))
	ptr[0] = Vector2(0, 0)
	check(rig.edge_dir(size).x < -0.9 and rig.edge_dir(size).y < -0.9, "top-left corner scrolls diagonally")
	ptr[0] = size / 2.0
	check(rig.edge_dir(size) == Vector2.ZERO, "middle of the screen: no scroll")
	ptr[0] = Vector2(size.x * 0.3, size.y - 1)
	focused[0] = false
	check(rig.edge_dir(size) == Vector2.ZERO, "window unfocused: no scroll")
	focused[0] = true
	rig._notification(Node.NOTIFICATION_WM_MOUSE_EXIT)
	check(rig.edge_dir(size) == Vector2.ZERO, "pointer left the window (unconfined): no scroll from its last spot")
	ptr[0] = Vector2(size.x * 0.5, size.y + 300)
	rig.selection_dragging = true
	check(rig.edge_dir(size).y > 0.9, "dragging a selection box out past the bottom edge keeps scrolling")
	rig.selection_dragging = false
	rig._notification(Node.NOTIFICATION_WM_MOUSE_ENTER)
	ptr[0] = Vector2(size.x * 0.3, size.y - 1)
	rig._middle_drag = true
	check(rig.edge_dir(size) == Vector2.ZERO, "no edge scroll during a middle-mouse drag")
	rig._middle_drag = false
	# Over the bottom HUD but away from the edge: no scroll; on the edge: scroll.
	ptr[0] = Vector2(size.x * 0.9, size.y - 120)
	check(g.hud.is_over_hud(ptr[0]) and rig.edge_dir(size) == Vector2.ZERO, "over the command card away from the edge: no scroll")
	# Real movement: a second at the right edge pans right, faster zoomed out.
	var start: Vector3 = rig.position
	ptr[0] = Vector2(size.x - 1, size.y * 0.4)
	for i in 30:
		rig._process(1.0 / 30.0)
	var near_move: float = rig.position.x - start.x
	rig.position = start
	rig._velocity = Vector2.ZERO
	rig.distance = rig.max_distance
	rig._target_distance = rig.max_distance
	for i in 30:
		rig._process(1.0 / 30.0)
	var far_move: float = rig.position.x - start.x
	check(near_move > 2.0 and far_move > near_move * 1.1, "edge scroll pans right, faster when zoomed out (%.1f vs %.1f)" % [near_move, far_move])
	rig.distance = 34.0
	rig._target_distance = 34.0
	rig.focus(start)
	ptr[0] = size / 2.0
	rig.edge_pan_enabled = false
	# --- Letters never move the camera (nothing selected) ---
	check(_held_key_moves(rig, KEY_RIGHT) > 1.0, "an arrow key pans (the check below can see movement)")
	for k in [KEY_W, KEY_A, KEY_S, KEY_D]:
		check(_held_key_moves(rig, k) == 0.0, "nothing selected: holding %s does not move the camera" % OS.get_keycode_string(k))

	# --- Box select ---
	var rect := Rect2(d.screen_of(workers[0]), Vector2.ZERO)
	for id in workers:
		rect = rect.expand(d.screen_of(id))
	rect = rect.grow(30)
	await d.drag(rect.position, rect.end)
	check(g.selection.ids == workers, "drag-box selects exactly the 5 workers (got %s)" % [g.selection.ids])
	await d.frames(1)
	# --- ...nor with units selected: they are hotkeys ---
	for k in [KEY_W, KEY_A, KEY_S, KEY_D]:
		check(_held_key_moves(rig, k) == 0.0, "workers selected: holding %s does not move the camera" % OS.get_keycode_string(k))
	# The held A above went down the hotkey path (it armed attack), not the camera.
	check(g.targeting == "attack", "held A with workers selected armed attack: a hotkey, not a pan")
	await d.key(KEY_ESCAPE)
	await d.key(KEY_A)
	check(g.targeting == "attack", "A with workers selected arms attack (hotkey path)")
	await d.key(KEY_ESCAPE)

	# --- Right-click move, then shift-queue a second waypoint ---
	var p1 := Vector3(g.BASES[0].x, 0, g.BASES[0].y + 12)
	var p2 := p1 + Vector3(8, 0, 0)
	await d.click(d.screen_of_ground(p1), MOUSE_BUTTON_RIGHT)
	await d.sim_ticks(1)
	check(workers.all(func(id: int) -> bool: return w.get_entity(id).order == Entity.Order.MOVE),
		"right-click on ground gives every worker a MOVE")
	await d.click(d.screen_of_ground(p2), MOUSE_BUTTON_RIGHT, true)
	await d.sim_ticks(1)
	var u0: Entity = w.get_entity(workers[0])
	check(u0.queue.size() == 1, "shift+right-click queues a waypoint (queue %d)" % u0.queue.size())
	var pts := OrderPaths.waypoints(w, u0)
	check(pts.size() == 3 and pts[1]["kind"] == "move" and pts[2]["kind"] == "move",
		"order line data: unit -> waypoint -> waypoint (%d points)" % pts.size())
	check(_has_marker(g, false), "move clicks flash a green ring")
	await d.sim_ticks(400)
	var at := Vector3(u0.position.x / 1000.0, 0, u0.position.y / 1000.0)
	check(Vector2(at.x, at.z).distance_to(Vector2(p2.x, p2.z)) < 2.5,
		"the worker walks the queued route to the last clicked point (%.1f away)" % Vector2(at.x, at.z).distance_to(Vector2(p2.x, p2.z)))
	# Walk them home again so the rest of the flow finds them on screen.
	await d.click(d.screen_of_ground(Vector3(g.BASES[0].x + 4, 0, g.BASES[0].y + 4)), MOUSE_BUTTON_RIGHT)
	await d.sim_ticks(400)

	# --- Single click, control group, mutate via command card ---
	var worker := workers[0]
	await d.click(d.screen_of(worker))
	var only_worker: Array[int] = [worker]
	check(g.selection.ids == only_worker, "left-click selects one worker")
	await d.key(KEY_1, true)
	check(g.selection.groups.get(1, []) == [worker], "ctrl+1 stores the group")
	var mutate_btn: Variant = d.card_slot("mutate_page")
	check(mutate_btn != null, "command card shows Mutate for a worker")
	await d.click(mutate_btn)
	var soldier_btn: Variant = d.card_slot("mutate", "mut_ant_worker_to_soldier")
	check(soldier_btn != null, "Mutate page lists the soldier mutation")
	if soldier_btn != null:
		await d.click(soldier_btn)
	check(g.targeting == "mutate", "picking the mutation arms building targeting")
	var forge_type: String = w.data.mutations["mut_ant_worker_to_soldier"].building
	var forge: Entity = d.first_of_kind(0, Entity.Kind.BUILDING, forge_type)
	await d.click(d.screen_of(forge.id))
	await d.sim_ticks(1)
	check(w.get_entity(worker).order == Entity.Order.MUTATE, "clicking the building sends the worker to mutate")
	var mutated := false
	for i in 2000:
		g._step_sim()
		for ev in w.events:
			if ev["type"] == "mutated":
				mutated = true
		if mutated:
			break
	await d.frames(2)
	check(mutated, "the mutation completes")
	check(g.selection.ids.size() == 1 and w.get_entity(g.selection.ids[0]).type_id == "ant_soldier",
		"the soldier that walks out is selected, as the worker was")
	await d.key(KEY_1)
	var sel: Array[int] = g.selection.ids
	check(sel.size() == 1 and w.get_entity(sel[0]).type_id == "ant_soldier",
		"group 1 now recalls the soldier that replaced the worker")

	# --- Tab cycles subgroups ---
	var w2 := d.ids_of(0, "ant_worker")[0]
	await d.click(d.screen_of(w2), MOUSE_BUTTON_LEFT, true)
	var types_before: String = g.selection.active_type()
	await d.key(KEY_TAB)
	check(g.selection.subgroup_types().size() == 2 and g.selection.active_type() != types_before,
		"Tab switches the active subgroup (%s -> %s)" % [types_before, g.selection.active_type()])

	# --- Double-click selects all workers on screen ---
	await d.click(d.screen_of(w2), MOUSE_BUTTON_LEFT, false, false, true)
	var all_workers: bool = g.selection.ids.size() >= 2 and g.selection.ids.all(
		func(id: int) -> bool: return w.get_entity(id).type_id == "ant_worker")
	check(all_workers, "double-click selects every worker on screen (%d)" % g.selection.ids.size())

	# --- Build via B hotkey + ghost placement ---
	await d.click(d.screen_of(w2))
	await d.key(KEY_B)
	check(g.hud.command_card.page() == "build", "B opens the build menu")
	var feeder_btn: Variant = d.card_slot("build", "ant_feeder")
	check(feeder_btn != null, "build menu lists the Feeder from data")
	if feeder_btn != null:
		await d.click(feeder_btn)
	check(g.placing == "ant_feeder", "choosing it enters placement mode")
	var hive: Entity = d.first_of_kind(0, Entity.Kind.BUILDING, "ant_hive")
	await d.click(d.screen_of(hive.id))
	await d.sim_ticks(1)
	check(g.placing == "ant_feeder" and w.get_entity(w2).order != Entity.Order.BUILD,
		"clicking on the hive is refused and placement stays armed")
	var site := Vector3(g.BASES[0].x - 14, 0, g.BASES[0].y - 2)
	await d.frames(2)
	check(g.ghost.visible, "ghost follows the cursor")
	await d.click(d.screen_of_ground(site))
	await d.sim_ticks(1)
	check(w.get_entity(w2).order == Entity.Order.BUILD, "a valid click sends the worker to build")
	check(g.placing.is_empty(), "placement ends after a normal click")
	var built := false
	for i in 4000:
		g._step_sim()
		if w.events.any(func(ev) -> bool: return ev["type"] == "construction_finished"):
			built = true
			break
	check(built, "the feeder gets built")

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

	check(_errors.count == 0, "no script errors during the run (%s)" % _errors.last)
	print("\n%d checks, %d failed" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)


func _hotkey_of(game: Node, action: String, arg: String) -> String:
	for b in game.hud.command_card.get_children():
		if b.action == action and b.arg == arg:
			return b.hotkey
	return ""


## An order ring is showing: red (attack) or green (move/gather).
func _has_marker(game: Node, red: bool) -> bool:
	for n in game.get_tree().get_nodes_in_group(&"order_markers"):
		if true:
			var c: Color = n.get_meta("color")
			if (red and c.r > 0.9 and c.g < 0.5) or (not red and c.g > 0.9 and c.r < 0.5):
				return true
	return false


## Nearest spot to `near` where `building` may be placed and that is on screen.
func _free_site(g: Node, building: String, near: Vector3) -> Vector3:
	var Placement = load("res://scripts/placement.gd")
	g.camera_rig.focus(near)
	for r in range(0, 20):
		for k in 12:
			var q := near + Vector3(cos(k * TAU / 12.0), 0, sin(k * TAU / 12.0)) * r
			if Placement.check(g.world, 0, building, q).is_empty() and not g.hud.is_over_hud(d.screen_of_ground(q)):
				return Placement.snap(q)
	return near


## An unfinished `type` within 1.5 units of `pos`, or null.
func _site_near(w, type: String, pos: Vector2i) -> Entity:
	for e in w.entities():
		if e.type_id == type and e.constructing and (e.position - pos).length() < 1500:
			return e
	return null


## Holds `key` (Input state, as a real key-down) while the camera runs for
## a second, then releases it; returns how far the camera moved.
func _held_key_moves(rig, key: Key) -> float:
	var start: Vector3 = rig.position
	rig._velocity = Vector2.ZERO
	for pressed: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = key
		e.physical_keycode = key
		e.pressed = pressed
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		if pressed:
			for i in 30:
				rig._process(1.0 / 30.0)
	var moved: float = rig.position.distance_to(start)
	rig.position = start
	rig._velocity = Vector2.ZERO
	return moved
