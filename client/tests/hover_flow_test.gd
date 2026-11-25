## Hover feedback in the real HUD (headless, pushed mouse motion): the
## highlight colour and cursor change with what is under the cursor and
## what is selected; A arms the red crosshair; Shift shows the detail card,
## enemy range and sight rings, and an own unit's order lines.
##   godot --headless --path client -s res://tests/hover_flow_test.gd
extends SceneTree

const Driver = preload("scenario_driver.gd")
const Entity = preload("res://sim/entity.gd")
const Fixed = preload("res://sim/fixed.gd")
const HoverInfo = preload("res://scripts/hover_info.gd")
const C = HoverInfo.Cursor
const K = HoverInfo.Kind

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
	var base: Vector2 = g.BASES[0]
	var hive: Entity = d.first_of_kind(0, Entity.Kind.BUILDING, "ant_hive")
	g.camera_rig.focus(Vector3(base.x, 0, base.y + 4))
	var foe: Entity = w.spawn_unit("ant_soldier", 1, Vector2i(Fixed.from_float(base.x + 6), Fixed.from_float(base.y + 6)))
	var creep: Entity = w.spawn_unit("ant_soldier", -1, Vector2i(Fixed.from_float(base.x - 6), Fixed.from_float(base.y + 7)))
	g._creep_levels[creep.id] = 5
	foe.speed = 0
	creep.speed = 0
	await d.frames(3)
	var workers := d.ids_of(0, "ant_worker")
	var node: Entity = null
	for e in w.entities():
		if e.kind == Entity.Kind.RESOURCE and (node == null or Fixed.dist(e.position, hive.position) < Fixed.dist(node.position, hive.position)):
			node = e
	g.selection.clear()

	await _hover(d.screen_of(workers[0]))
	check(g.hover.kind == K.FRIENDLY and g.hover.color == HoverInfo.FRIEND_COLOR, "own worker: green highlight")
	check(g.views.hovered == workers[0], "the hover ring follows the worker")
	check(g.hover.cursor == C.FRIEND, "nothing selected, over own: friendly cursor")
	check(g.hud.health_bars.hovered == workers[0], "name plate over the hovered worker")
	await _hover(d.screen_of(foe.id))
	check(g.hover.kind == K.ENEMY and g.hover.color == HoverInfo.ENEMY_COLOR, "enemy: red highlight")
	check(g.hover.cursor == C.ARROW, "nothing selected, over enemy: plain arrow")

	g.selection.box(d.entities(workers), false)
	await d.frames(1)
	await _hover(d.screen_of(foe.id))
	check(g.hover.cursor == C.ATTACK, "workers selected, over enemy: attack cursor")
	await _hover(d.screen_of(creep.id))
	check(g.hover.kind == K.NEUTRAL and g.hover.color == HoverInfo.difficulty(5)[0], "level 5 creep: orange (hard)")
	await _hover(d.screen_of(node.id))
	check(g.hover.cursor == C.GATHER and g.hover.kind == K.RESOURCE, "workers over a resource: gather cursor")
	await _hover(d.screen_of_ground(Vector3(base.x + 2, 0, base.y + 14)))
	check(g.hover.cursor == C.MOVE, "workers over ground: move cursor")
	await d.key(KEY_A)
	await _hover(d.screen_of_ground(Vector3(base.x + 2, 0, base.y + 14)))
	check(g.hover.cursor == C.ATTACK_CROSSHAIR, "after A: red crosshair")
	await d.key(KEY_ESCAPE)
	await _hover(d.screen_of_ground(Vector3(base.x + 2, 0, base.y + 14)))
	check(g.hover.cursor == C.MOVE, "Esc: back to the move cursor")

	# --- Shift: detail card, enemy reach and sight, own unit's orders ---
	_shift(true)
	await _hover(d.screen_of(foe.id))
	var lines: Array = Array(g.hover.details)
	check(lines.size() >= 3 and lines.any(func(l: String) -> bool: return l.contains("Damage") and l.contains("Range")),
		"Shift over an enemy: detail card with damage, attack type and range (%s)" % [lines])
	check(g.hover.ring_radius("reach") > 0.0 and g.hover.ring_radius("sight") > g.hover.ring_radius("reach"),
		"enemy attack-range and sight rings (%.1f, %.1f)" % [g.hover.ring_radius("reach"), g.hover.ring_radius("sight")])
	var mover: Entity = w.get_entity(workers[1])
	g.selection.click(w.get_entity(workers[0]), false)
	w.issue(g.Command.move(w.tick, 0, [mover.id] as Array[int], Vector2i(Fixed.from_float(base.x + 12), Fixed.from_float(base.y + 12))))
	await d.sim_ticks(1)
	await _hover(d.screen_of(mover.id))
	check(g.order_lines.selected.has(mover.id), "Shift over an own unit shows its order lines")
	check(Array(g.hover.details).any(func(l: String) -> bool: return l.begins_with("Doing: moving")), "and what it is doing")
	_shift(false)
	await _hover(d.screen_of(mover.id))
	check(g.hover.details.is_empty() and g.hover.ring_radius("reach") == 0.0, "release Shift: card and rings go")
	g.views.sync(0.0, g.selection.ids)
	var drawn := 0
	for k in g.views._ring_used:
		drawn += g.views._ring_used[k]
	check(drawn >= g.selection.ids.size() + 1, "the hover ring is drawn with the selection rings (%d)" % drawn)

	print("\n%d checks, %d failed" % [checks, failures.size()])
	Engine.time_scale = 1.0
	quit(0 if failures.is_empty() else 1)


func _hover(p: Vector2) -> void:
	d._motion(p)
	await d.frames(1)
	g_update()


func g_update() -> void:
	d.game._last_hover_pos = Vector2(-1, -1)
	d.game._update_hover()


func _shift(down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = KEY_SHIFT
	e.physical_keycode = KEY_SHIFT
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()
