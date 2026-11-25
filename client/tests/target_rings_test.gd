## Order feedback rings (target_rings.gd), headless with pushed clicks: the
## right colour and size per target, back to the pool after the pulse, a
## persistent ring on the attack target, fewer rings on low quality.
##   godot --headless --path client -s res://tests/target_rings_test.gd
extends SceneTree

const Driver = preload("scenario_driver.gd")
const Entity = preload("res://sim/entity.gd")
const Fixed = preload("res://sim/fixed.gd")
const TargetRings = preload("res://scripts/target_rings.gd")
const RenderSettings = preload("res://scripts/render_settings.gd")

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
	var rings = g.target_rings
	var base: Vector2 = g.BASES[0]
	g.camera_rig.focus(Vector3(base.x, 0, base.y + 4))
	var foe: Entity = w.spawn_unit("ant_soldier", 1, Vector2i(Fixed.from_float(base.x + 6), Fixed.from_float(base.y + 8)))
	foe.speed = 0
	await d.frames(2)
	var workers := d.ids_of(0, "ant_worker")
	g.selection.box(d.entities(workers), false)
	await d.frames(1)

	await d.click(d.screen_of(foe.id), MOUSE_BUTTON_RIGHT)
	var a: Array = rings.active()
	check(a.size() == 1 and a[0]["color"] == TargetRings.ENEMY and a[0]["id"] == foe.id, "right-click on an enemy: a red ring on it")
	var r: float = TargetRings.radius_of(foe)
	_age(rings, 0.3)
	check(rings.active().size() == 1 and rings.active()[0]["radius"] < r * 1.8 and rings.active()[0]["radius"] > r * 0.9,
		"it shrinks onto the target (%.2f, target %.2f)" % [rings.active()[0]["radius"], r])
	_age(rings, 0.4)
	check(rings.active().is_empty(), "after ~0.6 s it goes back to the pool")
	check(g.get_tree().get_nodes_in_group(&"order_markers").is_empty(), "and leaves the marker group")

	await d.click(d.screen_of_ground(Vector3(base.x - 4, 0, base.y + 14)), MOUSE_BUTTON_RIGHT)
	a = rings.active()
	check(a.size() == 1 and a[0]["color"] == g.MOVE_COLOR and a[0]["id"] == -1, "right-click on ground: green move marker")
	_age(rings, 0.3)
	check(rings.active()[0]["radius"] > 0.6, "the move marker expands")
	_age(rings, 0.5)

	var node: Entity = null
	for e in w.entities():
		if e.kind == Entity.Kind.RESOURCE and (node == null or Fixed.dist(e.position, foe.position) < Fixed.dist(node.position, foe.position)):
			node = e
	g.camera_rig.focus(Vector3(node.position.x / 1000.0, 0, node.position.y / 1000.0))
	await d.frames(2)
	await d.click(d.screen_of(node.id), MOUSE_BUTTON_RIGHT)
	a = rings.active()
	check(a.size() == 1 and a[0]["color"] == TargetRings.RESOURCE, "right-click on a resource: yellow ring")
	_age(rings, 1.0)

	var forge: Entity = d.first_of_kind(0, Entity.Kind.BUILDING, "ant_chitin_forge")
	g.camera_rig.focus(Vector3(forge.position.x / 1000.0, 0, forge.position.y / 1000.0 + 3))
	await d.frames(2)
	g.selection.click(w.get_entity(workers[0]), false)
	await d.frames(1)
	await d.click(d.screen_of(forge.id) + Vector2(0, -10), MOUSE_BUTTON_RIGHT)
	a = rings.active()
	check(a.size() == 1 and a[0]["color"] == TargetRings.FRIEND and a[0]["id"] == forge.id, "right-click on own building (enter): green ring")
	check(TargetRings.radius_of(forge) > TargetRings.radius_of(foe) * 1.5, "buildings get a bigger ring (footprint %.2f vs %.2f)" % [
		TargetRings.radius_of(forge), TargetRings.radius_of(foe)])
	_age(rings, 1.0)

	# --- Persistent ring on the attack target of the selected units ---
	var soldier: Entity = w.spawn_unit("ant_soldier", 0, Vector2i(Fixed.from_float(base.x + 6), Fixed.from_float(base.y + 10)))
	g.selection.click(soldier, false)
	w.issue(g.Command.attack(w.tick, 0, [soldier.id] as Array[int], foe.id))
	await d.sim_ticks(2)
	rings.show_attack_targets(g.selection.ids)
	check(rings.held_count() == 1, "a thin ring stays on the attack target while attacking")
	g.selection.clear()
	rings.show_attack_targets(g.selection.ids)
	check(rings.held_count() == 0, "and goes when the attacker is not selected")

	# --- Low quality: no persistent rings, small pool ---
	var level: String = RenderSettings.current_level
	RenderSettings.current_level = "low"
	g.selection.click(soldier, false)
	rings.show_attack_targets(g.selection.ids)
	check(rings.held_count() == 0, "low quality: no persistent ring")
	for i in 8:
		rings.on_ground(Vector3(base.x + i, 0, base.y), Color.WHITE)
	check(rings.active().size() == TargetRings.LOW_POOL, "low quality: at most %d pulses (%d)" % [TargetRings.LOW_POOL, rings.active().size()])
	RenderSettings.current_level = level

	print("\n%d checks, %d failed" % [checks, failures.size()])
	Engine.time_scale = 1.0
	quit(0 if failures.is_empty() else 1)


func _age(rings, seconds: float) -> void:
	var n := int(seconds / 0.05)
	for i in n:
		rings._process(0.05)
