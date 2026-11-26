## Regression for "clicking a building in the build menu shows no ghost,
## the hotkey does": every command-card button pressed with a real mouse
## click (press + release through the viewport, no motion afterwards) must
## leave the game in the same state as its hotkey. Build buttons must show
## the ghost at once, under the cursor, and the next world click places it.
## Mutation picks and spell targeting are covered the same way.
##   godot --headless --path client -s res://tests/click_hotkey_equivalence_test.gd
extends SceneTree

const Driver = preload("scenario_driver.gd")
const Entity = preload("res://sim/entity.gd")
const Fixed = preload("res://sim/fixed.gd")
const Placement = preload("res://scripts/placement.gd")
const InputMode = preload("res://scripts/ui/input_mode.gd")

var d: Driver
var g: Node
var failures: Array[String] = []
var checks := 0


func _init() -> void:
	_run.call_deferred()
	create_timer(200.0, true, false, true).timeout.connect(func() -> void:
		print("TIMEOUT")
		quit(1))


func check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		print("  FAIL  " + msg)
		failures.append(msg)
	else:
		print("  ok    " + msg)


func _run() -> void:
	d = Driver.new(self)
	await d.start()
	Engine.time_scale = 0.0
	g = d.game
	var w = g.world
	var card = g.hud.command_card
	w.add_resources(0, {"minerals": 20000, "food": 20000})
	var base: Vector2 = g.BASES[0]
	g.camera_rig.focus(Vector3(base.x, 0, base.y + 4))
	await d.frames(2)
	var worker: Entity = w.get_entity(d.ids_of(0, "ant_worker")[0])

	# --- Build menu: every building, by click with no motion afterwards ---
	await _select(worker)
	await d.key(KEY_B)
	var buildings: Array = card.visible_keys().filter(func(k: Dictionary) -> bool: return k["action"] == "build")
	check(not buildings.is_empty(), "the build menu lists buildings")
	for k: Dictionary in buildings:
		await _select(worker)
		await d.key(KEY_B)
		var btn: Control = _button(card, "build", k["arg"])
		var at: Vector2 = btn.get_global_rect().get_center()
		if btn.disabled:
			await _press_release(at)
			check(g.input_mode.is_normal() and not g.ghost.visible and not g.hud.last_message().is_empty(),
				"%s (locked) by click: says why, no ghost (%s)" % [k["arg"], g.hud.last_message()])
			await _reset()
			continue
		await _press_release(at)
		check(g.input_mode.mode == InputMode.Mode.BUILD_PLACE and g.placing == k["arg"], "%s by click: placing" % k["arg"])
		check(g.ghost.visible, "%s by click: ghost visible at once, no mouse motion needed" % k["arg"])
		var ground: Variant = g.camera_rig.screen_to_ground(at)
		if ground != null:
			var want: Vector3 = Placement.snap(ground)
			check(Vector2(g.ghost.position.x, g.ghost.position.z).distance_to(Vector2(want.x, want.z)) < 0.01,
				"%s: ghost under the cursor (%s vs %s)" % [k["arg"], g.ghost.position, want])
		check(g.ghost.dimmed, "%s: dimmed while the cursor is over the HUD" % k["arg"])
		# Same as the hotkey?
		var by_click := _state()
		await d.key(KEY_ESCAPE)
		await _select(worker)
		await d.key(KEY_B)
		await d.key(OS.find_keycode_from_string(k["key"]))
		check(_state() == by_click, "%s: click and hotkey give the same state (%s vs %s)" % [k["arg"], by_click, _state()])
		await d.key(KEY_ESCAPE)

	# The next world click places it.
	await _select(worker)
	await d.key(KEY_B)
	await _press_release(_button(card, "build", "ant_house").get_global_rect().get_center())
	var site := _free_spot("ant_house", Vector3(base.x - 8, 0, base.y + 9))
	d._motion(d.screen_of_ground(site))
	await d.frames(1)
	check(g.ghost.visible and not g.ghost.dimmed, "over the world: full ghost, green or red")
	await d.click(d.screen_of_ground(site))
	await d.sim_ticks(1)
	check(worker.order == Entity.Order.BUILD and g.input_mode.is_normal(), "the world click after the button places the building")

	# --- Every card button: click == hotkey (worker main page and sub-pages) ---
	for page_key in [KEY_NONE, KEY_T]:
		await _select(worker)
		if page_key != KEY_NONE:
			await d.key(page_key)
		var keys: Array = card.visible_keys()
		for k: Dictionary in keys:
			if k["action"] in ["stop", "hold", "burrow", "unburrow", "back", "build"]:
				continue
			await _select(worker)
			if page_key != KEY_NONE:
				await d.key(page_key)
			var b: Control = _button(card, k["action"], k["arg"])
			if b == null or b.disabled:
				continue
			await _press_release(b.get_global_rect().get_center())
			var by_click := _state()
			await _reset()
			await _select(worker)
			if page_key != KEY_NONE:
				await d.key(page_key)
			await d.key(OS.find_keycode_from_string(k["key"]))
			check(_state() == by_click, "%s %s: click == hotkey (%s vs %s)" % [k["action"], k["arg"], by_click, _state()])
			await _reset()

	# --- Spells: clicking a spell slot == its hotkey ---
	var hero: Entity = w.spawn_unit("hero_queen_ant", 0, Vector2i(Fixed.from_float(base.x + 2), Fixed.from_float(base.y + 8)))
	w.heroes.add_xp(hero, 3000)
	await _select(hero)
	for key in [KEY_Q, KEY_W, KEY_E]:
		await d.key(key, true)
		await d.sim_ticks(1)
	var bar = g.hud.ability_bar
	for i in 3:
		await _select(hero)
		await _press_release(bar._slots[i].get_global_rect().get_center())
		var by_click := _state()
		await _reset()
		await _select(hero)
		await d.key(OS.find_keycode_from_string(bar._slots[i].hotkey))
		check(_state() == by_click,
			"spell %s: click == hotkey (%s vs %s)" % [bar._abilities[i], by_click, _state()])
		await _reset()

	print("\n%d checks, %d failed" % [checks, failures.size()])
	Engine.time_scale = 1.0
	quit(0 if failures.is_empty() else 1)


## A real left click on the button: press and release through the viewport
## at the same spot, no motion afterwards.
func _press_release(at: Vector2) -> void:
	for pressed: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = at
		e.global_position = at
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		if pressed:
			var m := InputEventMouseMotion.new()
			m.position = at
			m.global_position = at
			root.push_input(m, true)
		root.push_input(e, true)
		await d.frames(1)
	await d.frames(1)


func _state() -> Array:
	return [g.input_mode.mode, g.input_mode.arg, g.hud.command_card.page(), g.ghost.visible, g.ability_input.is_active()]


func _select(e: Entity) -> void:
	g.selection.click(e, false)
	g.hud.command_card.show_main_page()
	await d.frames(1)


func _reset() -> void:
	await d.key(KEY_ESCAPE)
	await d.key(KEY_ESCAPE)
	g._cancel_targeting()
	g.hud.command_card.show_main_page()
	await d.frames(1)


func _button(card, action: String, arg: String) -> Control:
	for b in card.get_children():
		if b.visible and b.action == action and (arg.is_empty() or b.arg == arg):
			return b
	return null


func _free_spot(building: String, near: Vector3) -> Vector3:
	for r in range(0, 16):
		for k in 12:
			var q := near + Vector3(cos(k * TAU / 12.0), 0, sin(k * TAU / 12.0)) * r
			if Placement.check(g.world, 0, building, q).is_empty() and not g.hud.is_over_hud(d.screen_of_ground(q)):
				return Placement.snap(q)
	return near
