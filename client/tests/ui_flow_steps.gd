## The first half of the controls flow in ui_flow_test.gd (which extends
## this): camera edge scroll, box select and move orders, then single-click,
## control groups, mutation, subgroups and building.
extends "ui_flow_base.gd"


## Edge scroll, letters vs the camera, box select, right-click and shift-queued moves.
func _flow_camera_and_orders(g: Node3D, w, workers: Array[int]) -> void:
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


## Single click and control group, mutation, Tab, double-click, B-menu build.
## Returns the hive, which the training steps use next.
func _flow_select_mutate_build(g: Node3D, w, workers: Array[int]) -> Entity:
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
	return hive
