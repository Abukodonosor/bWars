## Every button puts the game in the right mode at once, the mode is
## visible (lit button, label by the cursor, cursor shape), the hotkey does
## the same as the click, and Esc / right-click cancel back to NORMAL.
## Headless, real HUD, pushed input.
##   godot --headless --path client -s res://tests/input_mode_flow_test.gd
extends SceneTree

const Driver = preload("scenario_driver.gd")
const Entity = preload("res://sim/entity.gd")
const Fixed = preload("res://sim/fixed.gd")
const InputMode = preload("res://scripts/ui/input_mode.gd")
const HoverInfo = preload("res://scripts/hover_info.gd")
const M = InputMode.Mode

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
	var card = g.hud.command_card
	var base: Vector2 = g.BASES[0]
	g.camera_rig.focus(Vector3(base.x, 0, base.y + 4))
	await d.frames(2)
	var workers := d.ids_of(0, "ant_worker")
	var hive: Entity = d.first_of_kind(0, Entity.Kind.BUILDING, "ant_hive")
	var ground := d.screen_of_ground(Vector3(base.x + 3, 0, base.y + 12))

	# --- Orders: click and hotkey each arm their mode; Esc / right-click cancel ---
	for row: Array in [["move", KEY_M, M.MOVE, HoverInfo.Cursor.CROSSHAIR], ["attack", KEY_A, M.ATTACK_MOVE, HoverInfo.Cursor.ATTACK_CROSSHAIR],
			["patrol", KEY_P, M.PATROL, HoverInfo.Cursor.CROSSHAIR], ["gather", KEY_G, M.GATHER_PICK, HoverInfo.Cursor.CROSSHAIR]]:
		for how in ["click", "key"]:
			g.selection.box(d.entities(workers), false)
			await d.frames(1)
			if how == "click":
				await d.click(_button(card, row[0]).get_global_rect().get_center())
			else:
				await d.key(row[1])
			check(g.input_mode.mode == row[2], "%s by %s: mode %s" % [row[0], how, M.keys()[row[2]]])
			check(_button(card, row[0]).active, "%s button is lit" % row[0])
			check(g.hud.health_bars.mode_label.begins_with(InputMode.LABELS[row[2]].left(6)), "label by the cursor: %s" % g.hud.health_bars.mode_label)
			d._motion(ground)
			await d.frames(1)
			g._update_hover()
			check(g.hover.cursor == row[3], "%s cursor" % row[0])
			if how == "click":
				await d.key(KEY_ESCAPE)
			else:
				await d.click(ground, MOUSE_BUTTON_RIGHT)
			check(g.input_mode.is_normal() and g.hud.health_bars.mode_label.is_empty() and not _button(card, row[0]).active,
				"%s: %s cancels back to NORMAL" % [row[0], "Esc" if how == "click" else "right-click"])
	# The next left click does the order.
	await d.key(KEY_A)
	await d.click(ground)
	await d.sim_ticks(1)
	check(w.get_entity(workers[0]).order == Entity.Order.ATTACK_MOVE and g.input_mode.is_normal(), "A, click ground: attack-move, mode ends")

	# --- Build: B opens the menu, a building arms placement with the ghost at once ---
	w.add_resources(0, {"minerals": 2000, "food": 2000})
	g.selection.click(w.get_entity(workers[0]), false)
	await d.frames(1)
	await d.key(KEY_B)
	check(card.page() == "build", "B opens the build menu")
	var house_btn: Control = _button(card, "build", "ant_house")
	d._motion(ground)
	await d.click(house_btn.get_global_rect().get_center())
	d._motion(ground)
	await d.frames(2)
	check(g.input_mode.mode == M.BUILD_PLACE and g.placing == "ant_house", "clicking the house arms placement")
	check(g.ghost.visible, "the ghost is under the cursor immediately")
	check(_button(card, "build_page").active, "Build stays lit while placing")
	await d.click(ground, MOUSE_BUTTON_LEFT, true)
	check(g.input_mode.mode == M.BUILD_PLACE, "Shift+click places and keeps placing")
	await d.key(KEY_ESCAPE)
	check(g.input_mode.is_normal() and not g.ghost.visible, "Esc ends placement")
	var saved: int = w.players[0]["minerals"]
	w.players[0]["minerals"] = 0
	await d.key(KEY_B)
	g._on_card_action("build", "ant_house")
	check(g.input_mode.is_normal() and g.hud.last_message().contains("Not enough minerals"), "cost is checked first: %s" % g.hud.last_message())
	w.players[0]["minerals"] = saved
	card.show_main_page()

	# --- Mutate: pick a mutation, the buildings that offer it glow ---
	await d.key(KEY_T)
	var mut_btn: Control = _button(card, "mutate", "mut_ant_worker_to_soldier")
	await d.click(mut_btn.get_global_rect().get_center())
	var forge: Entity = d.first_of_kind(0, Entity.Kind.BUILDING, "ant_chitin_forge")
	check(g.input_mode.mode == M.MUTATE_PICK and g.views.highlight_ids.has(forge.id), "mutation picked: the Chitin Forge is highlighted")
	await d.click(d.screen_of(forge.id))
	await d.sim_ticks(1)
	check(w.get_entity(workers[0]).order == Entity.Order.MUTATE and g.input_mode.is_normal() and g.views.highlight_ids.is_empty(),
		"clicking it sends the worker in and ends the mode")

	# --- Train: queues at once, no mode ---
	g.selection.click(hive, false)
	await d.frames(1)
	var before: int = hive.production.size()
	await d.click(_button(card, "train", "ant_worker").get_global_rect().get_center())
	await d.sim_ticks(1)
	check(hive.production.size() == before + 1 and g.input_mode.is_normal(), "Train queues immediately")

	# --- Rally: Y arms it on a building; the click sets it ---
	await d.key(KEY_Y)
	check(g.input_mode.mode == M.RALLY_SET and _button(card, "rally").active, "Y on the Hive arms Rally")
	await d.click(ground)
	await d.sim_ticks(1)
	check(not hive.rally_queue.is_empty() and g.input_mode.is_normal(), "the click sets the rally point")

	# --- Spells: target spells arm, heals pick friends, self spells cast at once ---
	var home := base + Vector2(2, 8)
	var hero: Entity = w.spawn_unit("hero_queen_ant", 0, Vector2i(Fixed.from_float(home.x), Fixed.from_float(home.y)))
	await d.frames(2)
	var avatar: Control = g.hud.hero_panel.get_node("Hero0")
	g.camera_rig.focus(Vector3(base.x + 30, 0, base.y + 30))
	await d.click(avatar.get_global_rect().get_center())
	check(g.selection.ids == ([hero.id] as Array[int]), "clicking the avatar selects the hero")
	var rig_xz := Vector2(g.camera_rig.position.x, g.camera_rig.position.z)
	check(rig_xz.distance_to(Vector2(home.x, home.y)) < 12.0, "and centres the camera on her")
	var bar = g.hud.ability_bar
	await d.click(bar._learn[0].get_global_rect().get_center())
	await d.sim_ticks(1)
	check(w.abilities.level_of(hero, "queen_lay_eggs") == 1, "clicking '+' learns directly")
	w.heroes.add_xp(hero, 2000)
	await d.sim_ticks(1)
	await d.key(KEY_E, true)
	await d.sim_ticks(1)
	await d.click(bar._slots[0].get_global_rect().get_center())
	check(g.input_mode.mode == M.ABILITY_TARGET and g.ability_input.is_active(), "Lay Eggs (point spell): target mode with range preview")
	await d.click(ground, MOUSE_BUTTON_RIGHT)
	check(g.input_mode.is_normal() and not g.ability_input.is_active(), "right-click cancels the spell")
	await d.key(KEY_E)
	check(g.input_mode.mode == M.HEAL_TARGET, "Royal Jelly (heal): pick a friendly unit (%s)" % M.keys()[g.input_mode.mode])
	await d.key(KEY_ESCAPE)
	check(g.input_mode.is_normal(), "Esc cancels")

	print("\n%d checks, %d failed" % [checks, failures.size()])
	Engine.time_scale = 1.0
	quit(0 if failures.is_empty() else 1)


func _button(card, action: String, arg := "") -> Control:
	for b in card.get_children():
		if b.visible and b.action == action and (arg.is_empty() or b.arg == arg):
			return b
	return null
