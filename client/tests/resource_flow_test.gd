## Resource nodes in the real HUD (headless, pushed input): click selects a
## node and the centre panel shows remaining / max, gatherers and an ETA;
## box selection skips nodes; right-click with workers still gathers; low
## nodes change look; a depleted node vanishes with a notice and a minimap
## ping; the top bar shows income per minute.
##   godot --headless --path client -s res://tests/resource_flow_test.gd
extends SceneTree

const Driver = preload("scenario_driver.gd")
const Entity = preload("res://sim/entity.gd")
const Fixed = preload("res://sim/fixed.gd")

var d: Driver
var failures: Array[String] = []
var checks := 0


func _init() -> void:
	_run.call_deferred()
	# Real time: the test sets Engine.time_scale to 0.
	create_timer(120.0, true, false, true).timeout.connect(func() -> void:
		print("TIMEOUT: resource flow did not finish")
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
	var panel = g.hud.selection_panel
	var hive: Entity = d.first_of_kind(0, Entity.Kind.BUILDING, "ant_hive")
	var node: Entity = null
	for e in w.entities():
		if e.kind == Entity.Kind.RESOURCE and e.resource_kind == "minerals":
			if node == null or Fixed.dist(e.position, hive.position) < Fixed.dist(node.position, hive.position):
				node = e
	g.camera_rig.focus(Vector3(node.position.x / 1000.0, 0, node.position.y / 1000.0))
	await d.frames(3)

	# --- Click selects the node; the panel describes it ---
	await d.click(d.screen_of(node.id))
	check(g.selection.ids == ([node.id] as Array[int]), "left-click selects the mineral node")
	check(panel._name.text == "Mineral Crystal" and panel._name_icon.visible, "panel: name with a crystal icon")
	check(panel._hp_text.text == "%d / %d" % [node.resource_amount, node.resource_max], "panel: remaining / max (%s)" % panel._hp_text.text)
	check(panel._stats.text.begins_with("Nobody gathering"), "panel: nobody gathering yet")
	g.views.hovered = -1   # the pointer is over the node: count only the selection ring
	g.views.sync(0.0, g.selection.ids)
	var rings := 0
	for k in g.views._ring_used:
		rings += g.views._ring_used[k]
	check(rings == 1, "the selected node has a ring (%d drawn)" % rings)
	g.hud.command_card.refresh()
	check(not g.hud.command_card.get_children().any(func(b) -> bool: return b.visible and b.action == "move"),
		"a node gets no orders on the card")

	# --- Box select skips nodes; right-click with workers gathers ---
	var workers := d.ids_of(0, "ant_worker")
	g.camera_rig.focus(Vector3(hive.position.x / 1000.0, 0, hive.position.y / 1000.0 + 4))
	await d.frames(3)
	var r := Rect2(d.screen_of(workers[0]), Vector2.ZERO)
	for id in workers:
		r = r.expand(d.screen_of(id))
	r = r.expand(d.screen_of(node.id))
	await d.drag(r.grow(30).position, r.grow(30).end)
	check(not g.selection.ids.has(node.id) and g.selection.ids.size() == workers.size(),
		"a box around workers and the node selects only the workers")
	await d.click(d.screen_of(node.id), MOUSE_BUTTON_RIGHT)
	await d.sim_ticks(1)
	check(workers.all(func(id: int) -> bool: return w.get_entity(id).order == Entity.Order.GATHER),
		"right-click on the node with workers selected gathers")
	await d.sim_ticks(200)
	await d.click(d.screen_of(node.id))
	await d.frames(2)
	check(panel._stats.text.begins_with("Gathering: 5 workers"), "panel: gatherer count (%s)" % panel._stats.text)
	check(panel._status.text.begins_with("Depleted in ~"), "panel: time to depletion (%s)" % panel._status.text)

	# --- Hover: the node under the cursor gets a label and tooltip ---
	d._motion(d.screen_of(node.id))
	g._last_hover_pos = Vector2(-1, -1)
	g._update_hover.call()
	check(g.hud.health_bars.hovered == node.id, "hovering the node marks it for its amount label and tooltip")

	# --- Low nodes look different ---
	var model: Node3D = g.views.model_of(node.id)
	var full_scale := model.scale.x
	node.resource_amount = node.resource_max / 5
	g.views.sync(0.0, g.selection.ids)
	var dimmed: Array = model.find_children("*", "GeometryInstance3D", true, false)
	check(model.scale.x < full_scale and (dimmed.is_empty() or dimmed[0].transparency > 0.0),
		"a low crystal shrinks and dims (scale %.2f -> %.2f)" % [full_scale, model.scale.x])

	# --- Income per minute in the top bar ---
	await d.sim_ticks(20 * 20)
	g.hud._income_refresh = 0.0
	await d.frames(2)
	check(g.hud.minerals_income.text.ends_with("/min"), "top bar shows minerals per minute (%s)" % g.hud.minerals_income.text)

	# --- Depletion: notice, minimap ping, node gone ---
	node.resource_amount = 6
	var pings_before: int = g.hud.minimap.ping_count()
	var gone := false
	for i in 1500:
		g._step_sim()
		if w.get_entity(node.id) == null:
			gone = true
			break
	await d.frames(2)
	check(gone, "the node is mined out")
	check(g.hud.last_message() == "Mineral patch depleted", "notice: %s" % g.hud.last_message())
	check(g.hud.minimap.ping_count() > pings_before, "minimap ping at the node")
	check(g.views.model_of(node.id) == null, "the node disappears")
	check(not g.selection.ids.has(node.id), "and leaves the selection")

	print("\n%d checks, %d failed" % [checks, failures.size()])
	Engine.time_scale = 1.0
	quit(0 if failures.is_empty() else 1)
