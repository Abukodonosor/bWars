## Rally routes from the HUD (headless, pushed input): set / Shift-append /
## replace, Rally (Y) and attack rally (A) modes, numbered markers while
## selected or with Shift, Ctrl+click removes a waypoint (buildings and
## units, shared code), Ctrl+Y and Clear, several buildings at once, and a
## trained unit walking the route.
##   godot --headless --path client -s res://tests/rally_route_flow_test.gd
extends SceneTree

const Driver = preload("scenario_driver.gd")
const Entity = preload("res://sim/entity.gd")
const Fixed = preload("res://sim/fixed.gd")
const InputMode = preload("res://scripts/ui/input_mode.gd")

var d: Driver
var g: Node
var failures: Array[String] = []
var checks := 0


func _init() -> void:
	_run.call_deferred()
	create_timer(150.0, true, false, true).timeout.connect(func() -> void:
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
	g = d.game
	var w = g.world
	var base: Vector2 = g.BASES[0]
	g.camera_rig.focus(Vector3(base.x, 0, base.y + 4))
	await d.frames(2)
	var hive: Entity = d.first_of_kind(0, Entity.Kind.BUILDING, "ant_hive")
	var forge: Entity = d.first_of_kind(0, Entity.Kind.BUILDING, "ant_chitin_forge")
	var a := Vector3(base.x + 6, 0, base.y + 10)
	var b := Vector3(base.x - 6, 0, base.y + 12)
	var c := Vector3(base.x + 12, 0, base.y + 6)
	var node: Entity = null
	for e in w.entities():
		if e.kind == Entity.Kind.RESOURCE and (node == null or Fixed.dist(e.position, hive.position) < Fixed.dist(node.position, hive.position)):
			node = e

	g.selection.click(hive, false)
	await d.frames(1)
	await d.click(d.screen_of_ground(a), MOUSE_BUTTON_RIGHT)
	await d.sim_ticks(1)
	check(hive.rally_queue.size() == 1, "right-click: one rally point")
	await d.click(d.screen_of_ground(b), MOUSE_BUTTON_RIGHT, true)
	await d.click(d.screen_of(node.id), MOUSE_BUTTON_RIGHT, true)
	await d.sim_ticks(1)
	check(hive.rally_queue.size() == 3 and hive.rally_queue[2].order == Entity.Order.GATHER, "Shift+right-click appends (last: gather on the node)")
	await d.frames(1)
	var marks: Array = g.hud.health_bars.route_marks.filter(func(m: Dictionary) -> bool: return m["id"] == hive.id)
	check(marks.size() == 3 and marks.map(func(m: Dictionary) -> int: return m["n"]) == [1, 2, 3], "numbered markers 1 2 3 while selected")
	check(g.order_lines.selected.has(hive.id), "the route line is drawn")

	# Ctrl+click on marker 2 removes it.
	await d.click(g.camera_rig.camera.unproject_position(marks[1]["at"]), MOUSE_BUTTON_LEFT, false, true)
	await d.sim_ticks(1)
	check(hive.rally_queue.size() == 2 and hive.rally_queue[1].order == Entity.Order.GATHER, "Ctrl+click removed waypoint 2")

	await d.click(d.screen_of_ground(c), MOUSE_BUTTON_RIGHT)
	await d.sim_ticks(1)
	check(hive.rally_queue.size() == 1, "right-click without Shift replaces the route")

	# Y, then Shift-clicks keep adding; A makes attack points.
	await d.key(KEY_Y)
	check(g.input_mode.mode == InputMode.Mode.RALLY_SET, "Y arms Rally")
	await d.click(d.screen_of_ground(a), MOUSE_BUTTON_LEFT, true)
	check(g.input_mode.mode == InputMode.Mode.RALLY_SET, "Shift+click keeps Rally armed")
	await d.click(d.screen_of_ground(b))
	await d.sim_ticks(1)
	check(hive.rally_queue.size() == 1, "plain click replaces the Shift-built route (%d)" % hive.rally_queue.size())
	check(g.input_mode.is_normal(), "and ends the mode")
	await d.key(KEY_A)
	check(g.input_mode.mode == InputMode.Mode.RALLY_SET and g.input_mode.arg == "attack", "A on a building card: attack rally")
	await d.click(d.screen_of_ground(c), MOUSE_BUTTON_LEFT, true)
	await d.key(KEY_ESCAPE)
	await d.sim_ticks(1)
	check(hive.rally_queue[-1].order == Entity.Order.ATTACK_MOVE, "attack-move waypoint added")

	# Not selected: no markers; Shift shows every building's route.
	g.selection.clear()
	await d.frames(2)
	check(g.hud.health_bars.route_marks.is_empty(), "deselected: no route shown")
	_shift(true)
	await d.frames(2)
	check(g.hud.health_bars.route_marks.any(func(m: Dictionary) -> bool: return m["id"] == hive.id), "Shift shows it again")
	_shift(false)

	# Ctrl+Y and the Clear button.
	g.selection.click(hive, false)
	await d.frames(1)
	await d.key(KEY_Y, true)
	await d.sim_ticks(1)
	check(hive.rally_queue.is_empty(), "Ctrl+Y clears the route")
	await d.click(d.screen_of_ground(a), MOUSE_BUTTON_RIGHT)
	await d.sim_ticks(1)
	g.hud.command_card.refresh()
	await d.key(KEY_C)
	await d.sim_ticks(1)
	check(hive.rally_queue.is_empty(), "Clear (C) on the card clears it")

	# Several buildings at once.
	g.selection.box(d.entities([hive.id, forge.id] as Array[int]), false)
	if g.selection.ids.size() < 2:
		g.selection.ids = [hive.id, forge.id] as Array[int]
	await d.frames(1)
	await d.click(d.screen_of_ground(a), MOUSE_BUTTON_RIGHT)
	await d.sim_ticks(1)
	check(hive.rally_queue.size() == 1 and forge.rally_queue.size() == 1, "both selected buildings get the route")

	# A trained worker walks the route.
	g.selection.click(hive, false)
	await d.frames(1)
	await d.click(d.screen_of_ground(b), MOUSE_BUTTON_RIGHT, true)
	await d.sim_ticks(1)
	w.add_resources(0, {"food": 500, "minerals": 500})
	w.issue(g.Command.train(w.tick, 0, hive.id, "ant_worker"))
	var out: Entity = null
	for i in 3000:
		g._step_sim()
		for ev in w.events:
			if ev["type"] == "trained" and ev["building"] == hive.id:
				out = w.get_entity(ev["id"])
		if out != null:
			break
	check(out != null and out.order == Entity.Order.MOVE and out.queue.size() == 1, "the new worker heads to waypoint 1 with waypoint 2 queued")

	# Units share the marker and removal code.
	var worker: Entity = w.get_entity(d.ids_of(0, "ant_worker")[0])
	g.selection.click(worker, false)
	await d.frames(1)
	for p in [a, b, c]:
		await d.click(d.screen_of_ground(p), MOUSE_BUTTON_RIGHT, p != a)
	await d.sim_ticks(1)
	await d.frames(1)
	var um: Array = g.hud.health_bars.route_marks.filter(func(m: Dictionary) -> bool: return m["id"] == worker.id)
	check(um.size() == 3, "a unit's queued moves are numbered too (%d)" % um.size())
	if um.size() == 3:
		await d.click(g.camera_rig.camera.unproject_position(um[1]["at"]), MOUSE_BUTTON_LEFT, false, true)
		await d.sim_ticks(1)
		check(worker.queue.size() == 1 and Vector2(worker.target_pos).distance_to(Vector2(g._fp3(a))) < 600.0,
			"Ctrl+click removed the unit's waypoint 2 (now %d queued)" % worker.queue.size())

	print("\n%d checks, %d failed" % [checks, failures.size()])
	Engine.time_scale = 1.0
	quit(0 if failures.is_empty() else 1)


func _shift(down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = KEY_SHIFT
	e.physical_keycode = KEY_SHIFT
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()
