## Every command card of every own unit and building type (ants and
## spiders; base faction and both ant species), on every page: each visible
## button has a hotkey, no key appears twice, and keys come from the table
## in scripts/ui/hotkeys.gd (orders sit in their fixed slots).
##   godot --headless --path client -s res://tests/hotkey_cards_test.gd
extends SceneTree

const Driver = preload("scenario_driver.gd")
const Entity = preload("res://sim/entity.gd")
const Fixed = preload("res://sim/fixed.gd")
const Hotkeys = preload("res://scripts/ui/hotkeys.gd")

var d: Driver
var failures: Array[String] = []
var checks := 0
var cards := 0


func _init() -> void:
	_run.call_deferred()
	create_timer(180.0, true, false, true).timeout.connect(func() -> void:
		print("TIMEOUT")
		quit(1))


func check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		print("  FAIL  " + msg)
		failures.append(msg)


func _run() -> void:
	d = Driver.new(self)
	await d.start()
	Engine.time_scale = 0.0
	var g := d.game
	var w = g.world
	var card = g.hud.command_card
	w.add_resources(0, {"food": 5000, "minerals": 5000})
	var spot := Vector2i(Fixed.from_float(g.BASES[0].x + 6), Fixed.from_float(g.BASES[0].y + 10))
	for sp in ["", "red_ants", "yellow_ants"]:
		card.species = sp
		var ids: Array = w.data.units.keys()
		ids.sort()
		for unit_id: String in ids:
			var faction: String = w.data.units[unit_id].faction
			if faction != "ants" and faction != "spiders":
				continue
			var u: Entity = w.spawn_unit(unit_id, 0, spot)
			await _check_entity(g, card, u, "%s [%s]" % [unit_id, sp])
			u.alive = false
			w.step()
		var bids: Array = w.data.buildings.keys()
		bids.sort()
		for bid: String in bids:
			var b: Entity = w.spawn_building(bid, 0, spot + Vector2i(20000, 0))
			await _check_entity(g, card, b, "%s [%s]" % [bid, sp])
			b.alive = false
			w.step()
	print("%d cards checked, %d checks, %d failed" % [cards, checks, failures.size()])
	Engine.time_scale = 1.0
	quit(0 if failures.is_empty() else 1)


func _check_entity(g: Node, card, e: Entity, label: String) -> void:
	g.selection.click(e, false)
	await d.frames(2)
	card.show_main_page()
	_check_page(card, label + " main")
	var keys: Array = card.visible_keys().map(func(k: Dictionary) -> String: return k["key"])
	for action: String in Hotkeys.ORDERS:
		for k: Dictionary in card.visible_keys():
			if k["action"] == action:
				check(k["slot"] == Hotkeys.ORDERS[action][0] and k["key"] == Hotkeys.ORDERS[action][1],
					"%s: %s in its fixed slot %s with %s (got slot %d key %s)" % [label, action,
					Hotkeys.ORDERS[action][0], Hotkeys.ORDERS[action][1], k["slot"], k["key"]])
	for page_key in ["B", "T", "K", "L"]:
		if keys.has(page_key):
			card.handle_hotkey(OS.find_keycode_from_string(page_key))
			if card.page() != "main":
				_check_page(card, "%s %s" % [label, card.page()])
			card.show_main_page()


func _check_page(card, label: String) -> void:
	cards += 1
	var seen := {}
	for b in card.get_children():
		if not b.visible or b.action.is_empty():
			continue
		# Passive abilities and auras are shown for information, not pressed.
		if b.action == "ability" and b.hotkey.is_empty():
			continue
		check(not b.hotkey.is_empty(), "%s: '%s' has no hotkey" % [label, b.action])
		check(not seen.has(b.hotkey), "%s: key %s used twice (%s and %s)" % [label, b.hotkey, seen.get(b.hotkey, ""), b.action])
		seen[b.hotkey] = b.action
		check(b.hotkey == "Esc" or (b.hotkey.length() == 1 and b.hotkey >= "A" and b.hotkey <= "Z"),
			"%s: '%s' key %s is a letter" % [label, b.action, b.hotkey])
