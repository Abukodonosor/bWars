## Hero and ability controls end to end: injected mouse and keyboard on the
## real main scene, checking the sim got the right Commands.
##   godot --headless --path client -s res://tests/ability_flow_test.gd
## Covers: hero panel select, Ctrl+hotkey / "+" learning, Q targeting with
## range circle, eggs, shift-queued casts, move cancels a windup, autocast
## toggle, smart cast, hold (H), patrol (P) with shift waypoints, focus fire,
## Tab subgroups, level-up and revive notifications, revive from the panel.
extends SceneTree

const Driver = preload("scenario_driver.gd")
const Entity = preload("res://sim/entity.gd")
const Fixed = preload("res://sim/fixed.gd")
const TestRunner = preload("res://sim/tests/test_runner.gd")

var d: Driver
var failures: Array[String] = []
var checks := 0
var _errors: TestRunner.ErrorCounter
## Every sim event seen since the last clear (events reset each tick).
var seen: Array[Dictionary] = []


func _init() -> void:
	_errors = TestRunner.ErrorCounter.new()
	OS.add_logger(_errors)
	_run.call_deferred()
	create_timer(150.0).timeout.connect(func() -> void:
		print("TIMEOUT: ability flow did not finish")
		quit(1))


func check(cond: bool, msg: String) -> void:
	checks += 1
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond:
		failures.append(msg)


## Steps the game's own sim loop, remembering every event.
func ticks(n: int) -> void:
	for i in n:
		d.game._step_sim()
		seen.append_array(d.game.world.events)
	await d.frames(2)


func saw(type: String) -> bool:
	return seen.any(func(e: Dictionary) -> bool: return e["type"] == type)


func _ground(p: Vector2) -> Vector2:
	return d.screen_of_ground(Vector3(p.x, 0, p.y))


func _run() -> void:
	d = Driver.new(self)
	await d.start()
	# Only ticks() advances the sim, so every event is seen and runs are repeatable.
	Engine.time_scale = 0.0
	var g := d.game
	var w = g.world
	w.add_resources(0, {"food": 2000, "minerals": 2000})
	var base: Vector2 = g.BASES[0]
	var home := base + Vector2(2, 8)
	var hero: Entity = w.spawn_unit("hero_queen_ant", 0, Vector2i(Fixed.from_float(home.x), Fixed.from_float(home.y)))
	g.camera_rig.focus(Vector3(home.x, 0, home.y + 2))
	await d.frames(4)

	# --- Workers heal: Healing Spit on E, energy shown ---
	var worker: Entity = d.first_of_kind(0, Entity.Kind.UNIT, "ant_worker")
	var patient: Entity = w.spawn_unit("ant_soldier", 0, worker.position + Vector2i(1500, 0))
	patient.hp = 100
	g.selection.click(worker, false)
	await d.frames(3)
	var wbar = g.hud.ability_bar
	check(wbar.visible and wbar._slots[0].ability_id == "ant_healing_spit", "worker bar shows Healing Spit")
	check(wbar._slots[0].hotkey == "E", "on E (a free card key)")
	check(wbar._title.text.contains("Energy 45/45"), "energy shown: %s" % wbar._title.text)
	await d.key(KEY_E)
	check(g.ability_input.is_active(), "E arms Healing Spit")
	await d.click(d.screen_of(patient.id))
	await ticks(20)
	check(saw("heal_spit") and patient.hp > 100, "worker spit heals the soldier (%d)" % patient.hp)
	patient.alive = false

	# --- Hero panel: a card per hero, click selects ---
	var card: Control = g.hud.hero_panel.get_node_or_null("Hero0")
	check(card != null and card.visible, "hero panel shows a card for the queen")
	var attrs: Array = g.hud.hero_panel.card_info(0)["attrs"]
	check(attrs.size() == 3 and attrs[0][0] == "STR" and attrs[0][2], "card lists attributes, strength primary (%s)" % [attrs])
	await d.click(card.get_global_rect().get_center())
	check(g.selection.ids == ([hero.id] as Array[int]), "clicking the card selects the hero")
	var bar = g.hud.ability_bar
	check(bar.visible, "ability bar shows for the hero")
	check(not g.camera_rig.letter_keys_pan, "with the hero selected, W is an ability key, not camera pan")
	await d.frames(2)
	var hk: Array = [bar._slots[0].hotkey, bar._slots[1].hotkey, bar._slots[2].hotkey, bar._slots[3].hotkey]
	check(hk == ["Q", "W", "E", "R"], "Q W E R are the queen's own four abilities (%s)" % [hk])
	var egg_slot: int = bar._abilities.find("queen_soldier_egg")
	check(egg_slot >= 4 and bar._slots[egg_slot].locked_level == 3, "Soldier Egg shown greyed: unlocks at level 3")
	check(bar._slots[egg_slot].tooltip_text.begins_with("Unlocks at level 3"), "with that in its tooltip")
	check(g.hud.hero_panel.card_info(0)["next"] == "Next at 2: Royal Succession", "card shows the next unlock")
	check(bar._slots[0].hotkey == "Q", "first slot is Q")

	# --- Learn with Ctrl+Q ---
	await d.key(KEY_Q, true)
	await ticks(1)
	check(w.abilities.level_of(hero, "queen_lay_eggs") == 1, "Ctrl+Q learns Lay Eggs")
	check(w.heroes.record_of(hero).points == 0, "skill point spent")

	# --- Q arms targeting with a range circle; click lays eggs ---
	await d.key(KEY_Q)
	check(g.ability_input.is_active(), "Q arms Lay Eggs targeting")
	check(g.hud.targeting_hint.visible, "targeting hint shown")
	await d.frames(2)
	check(g.ability_input._range_ring.visible, "range circle around the caster")
	var food_before: int = w.players[0]["food"]
	await d.click(_ground(home + Vector2(3, 0)))
	await ticks(1)
	check(hero.order == Entity.Order.CAST, "click starts the cast")
	check(not g.ability_input.is_active(), "targeting ends after an unshifted click")
	await ticks(30)
	check(saw("egg_laid"), "eggs laid")
	check(w.players[0]["food"] == food_before - 20, "eggs cost 20 food")
	await ticks(110)
	check(saw("egg_hatched") and not d.ids_of(0, "ant_broodling").is_empty(), "broodlings hatch")

	# --- Level-up notification, then learn Formic Spray twice with the + button / Ctrl+W ---
	seen.clear()
	var victim: Entity = w.spawn_unit("ant_worker", 1, hero.position + Vector2i(1200, 0))
	victim.hp = 1
	w.heroes.add_xp(hero, 495)  # a worker kill (10 xp) crosses 500 -> level 3
	await d.click(d.screen_of(victim.id), MOUSE_BUTTON_RIGHT)
	for i in 60:
		await ticks(1)
		if saw("hero_level_up"):
			break
	check(saw("hero_level_up"), "kill XP levels the hero")
	check(g.hud.message_label.text.contains("reached level 3"), "level-up message: %s" % g.hud.message_label.text)
	check(g.hud.message_label.text.contains("Unlocked: Soldier Egg"), "with the unlock popup")
	check(seen.any(func(e: Dictionary) -> bool: return e["type"] == "hero_level_up" and e["level"] == 3 \
		and e["unlocks"] == [{"kind": "ability", "name": "Soldier Egg"}]), "level-up event lists the unlock")
	await d.frames(2)
	check(bar._slots[egg_slot].locked_level == 0 and bar._slots[egg_slot].hotkey == "T", "Soldier Egg now castable on T")
	await d.frames(3)
	# WC3 card: L opens Learn, the "+" buttons sit in the command card.
	await d.key(KEY_L)
	var plus: Variant = _card_button("learn", "queen_formic_spray")
	check(plus != null and not plus.disabled, "learn + button for Formic Spray (card, after L)")
	if plus != null:
		await d.click(plus.get_global_rect().get_center())
	await ticks(1)
	await d.key(KEY_W, true)
	await ticks(1)
	check(w.abilities.level_of(hero, "queen_formic_spray") == 2, "learned Formic Spray rank 2 (+ then Ctrl+W)")

	# --- Shift-queued casts ---
	var foes: Array[int] = []
	for i in 3:
		foes.append(w.spawn_unit("spider_spiderling", 1, hero.position + Vector2i(4000, i * 800 - 800)).id)
		w.get_entity(foes[-1]).speed = 0
	await d.key(KEY_S)
	await ticks(1)
	await d.key(KEY_W)
	var spot := Vector2(Fixed.to_float(hero.position.x) + 4, Fixed.to_float(hero.position.y))
	await d.click(_ground(spot), MOUSE_BUTTON_LEFT, true)
	check(g.ability_input.is_active(), "shift keeps the ability armed")
	await d.click(_ground(spot + Vector2(0, 1)), MOUSE_BUTTON_LEFT, true)
	await ticks(1)
	check(hero.order == Entity.Order.CAST and hero.queue.size() == 1, "shift-click queues the second cast")
	await d.key(KEY_ESCAPE)
	check(not g.ability_input.is_active(), "Esc disarms")

	# --- A move during the windup cancels it ---
	await d.key(KEY_X)
	await ticks(1)
	hero.ability_state.cooldowns.clear()
	seen.clear()
	await d.key(KEY_W)
	await d.click(_ground(spot))
	await ticks(3)
	check(saw("cast_started") and not saw("ability_cast"), "windup in progress")
	var mana_before: int = w.abilities.mana(hero)
	await d.click(_ground(home - Vector2(2, 0)), MOUSE_BUTTON_RIGHT)
	await ticks(2)
	check(saw("cast_cancelled"), "right-click move cancels the windup")
	check(w.abilities.mana(hero) >= mana_before, "no mana spent")
	await ticks(20)
	check(not saw("ability_cast"), "spell never lands")

	# --- Autocast toggle (right-click the slot) ---
	w.heroes.add_xp(hero, 1000)
	await d.frames(2)
	await d.key(KEY_L)
	var jelly: Variant = _card_button("learn", "queen_royal_jelly")
	if jelly != null:
		await d.click(jelly.get_global_rect().get_center())
	await ticks(1)
	g.hud.command_card.show_main_page()
	check(w.abilities.level_of(hero, "queen_royal_jelly") == 1, "learned Royal Jelly")
	await d.frames(2)
	await d.click(bar._slots[2].get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	await ticks(1)
	check(w.abilities.autocast_on(hero, "queen_royal_jelly"), "right-click turns autocast on")

	# --- Smart cast: the hotkey casts at the cursor without a click ---
	g.ability_input.smart_cast = true
	hero.ability_state.cooldowns.clear()
	d._motion(_ground(spot))
	await d.frames(1)
	await d.key(KEY_Q)
	await ticks(1)
	check(hero.order == Entity.Order.CAST and hero.ability_id == "queen_lay_eggs", "smart cast fires on the hotkey")
	check(not g.ability_input.is_active(), "no targeting left armed")
	g.ability_input.smart_cast = false

	# --- Army micro: hold, patrol + shift waypoint, focus fire, Tab ---
	var army: Array[int] = []
	for i in 5:
		army.append(w.spawn_unit("ant_soldier", 0, hero.position + Vector2i(i * 900 - 1800, 2500)).id)
	g.selection.box(d.entities(army), false)
	await d.frames(2)
	await d.key(KEY_H)
	await ticks(1)
	check(army.all(func(id: int) -> bool: return w.get_entity(id).order == Entity.Order.HOLD), "H holds position")
	await d.key(KEY_P)
	check(g.targeting == "patrol", "P arms patrol")
	# Unshifted first: a shift order behind Hold would wait forever (Hold never ends).
	await d.click(_ground(home + Vector2(0, 8)))
	await ticks(1)
	await d.key(KEY_P)
	await d.click(_ground(home + Vector2(5, 8)), MOUSE_BUTTON_LEFT, true)
	await ticks(1)
	var s0: Entity = w.get_entity(army[0])
	check(s0.order == Entity.Order.PATROL and s0.patrol.size() == 3, "patrol with a shift waypoint (%d points)" % s0.patrol.size())
	await d.key(KEY_ESCAPE)
	var target: Entity = w.get_entity(foes[0])
	await d.click(d.screen_of(target.id), MOUSE_BUTTON_RIGHT)
	await ticks(1)
	check(army.all(func(id: int) -> bool:
		var u: Entity = w.get_entity(id)
		return u.order == Entity.Order.ATTACK and u.attack_target == target.id), "right-click focuses every unit on one enemy")
	var mixed: Array[int] = army.duplicate()
	mixed.append(hero.id)
	g.selection.box(d.entities(mixed), false)
	await d.frames(2)
	check(hero.type_id == "hero_queen_ant_hybrid", "by now the queen evolved into the Winged Queen (%s)" % hero.type_id)
	check(g.hud.hero_panel.card_info(0)["name"] == "Winged Queen", "card shows the form name")
	check(w.data.heroes.has(g.selection.active_type()), "hero (in any form) is the first subgroup")
	check(bar.shown_unit() == hero, "bar shows the hero")
	await d.key(KEY_TAB)
	await d.frames(2)
	check(g.selection.active_type() == "ant_soldier", "Tab cycles to the soldiers")
	check(bar.shown_unit() != null and bar.shown_unit().type_id == "ant_soldier", "bar follows: Soldier Charge")

	# --- Death and revive from the hero panel ---
	seen.clear()
	var altar: Entity = w.spawn_building("ant_royal_altar", 0, Vector2i(Fixed.from_float(base.x - 10), Fixed.from_float(base.y + 14)))
	var killer: Entity = w.spawn_unit("spider_widow", 1, hero.position + Vector2i(800, 0))
	hero.hp = 1
	w.issue(w.Command.attack(w.tick, 1, [killer.id] as Array[int], hero.id))
	for i in 80:
		await ticks(1)
		if saw("hero_died"):
			break
	check(saw("hero_died"), "hero dies")
	check(g.hud.message_label.text.contains("has fallen"), "death notice: %s" % g.hud.message_label.text)
	killer.alive = false
	await d.frames(3)
	await d.click(card.get_global_rect().get_center())
	await ticks(1)
	# The game also steps in real time during awaits, so check state, not the event log.
	var rec = w.heroes.heroes_of(0)[0]
	check(rec.altar_id == altar.id, "clicking the fallen hero's card revives at the altar")
	for i in 900:
		await ticks(1)
		if not rec.dead:
			break
	check(not rec.dead and w.get_entity(rec.entity_id) != null, "hero revived")
	check(rec.level == w.data.heroes["hero_queen_ant"].max_level or rec.level >= 5, "keeps her level (%d)" % rec.level)
	check(g.hud.message_label.text.contains("revived"), "revive notice: %s" % g.hud.message_label.text)

	check(_errors.count == 0, "no script errors during the run (%s)" % _errors.last)
	OS.remove_logger(_errors)
	print("\n%d checks, %d failed" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)


## A visible command card button with this action and arg, or null.
func _card_button(action: String, arg: String) -> Variant:
	for b in d.game.hud.command_card.get_children():
		if b.visible and b.action == action and b.arg == arg:
			return b
	return null
