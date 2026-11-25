## WC3 HUD layout, headless: minimap bottom-left, selection info centre,
## command card bottom-right with spells in its cells, hero avatars down
## the left edge, resources top-right, clock top-centre; nothing overlaps,
## the bottom HUD stays 250 px tall and fits 16:10 (the HUD is laid out in
## 900 px-tall virtual pixels, so only the width varies: 1440 for 16:10).
##   godot --headless --path client -s res://tests/hud_layout_test.gd
## Exits 0 on success, 1 on any failed check.
extends SceneTree

const Driver = preload("scenario_driver.gd")
const Entity = preload("res://sim/entity.gd")
const Fixed = preload("res://sim/fixed.gd")
const Hotkeys = preload("res://scripts/ui/hotkeys.gd")

var d: Driver
var failures: Array[String] = []
var checks := 0


func _init() -> void:
	_run.call_deferred()
	create_timer(120.0, true, false, true).timeout.connect(func() -> void:
		print("TIMEOUT: HUD layout test did not finish")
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
	var hud = g.hud
	var card = hud.command_card
	var bar = hud.ability_bar
	var panel = hud.selection_panel
	var base: Vector2 = g.BASES[0]
	var home := base + Vector2(2, 8)
	var hero: Entity = w.spawn_unit("hero_queen_ant", 0, Vector2i(Fixed.from_float(home.x), Fixed.from_float(home.y)))
	await d.frames(3)
	await d.key(KEY_F1)
	await d.frames(4)
	check(g.selection.ids == ([hero.id] as Array[int]), "F1 selects the first hero")
	var vp: Vector2 = root.get_visible_rect().size

	# --- Frame: where everything sits ---
	var bottom: Rect2 = hud.get_node("%BottomBar").get_global_rect()
	var mm: Rect2 = hud.minimap.get_global_rect()
	var centre: Rect2 = panel.get_global_rect()
	var card_r: Rect2 = card.get_global_rect()
	var top: Rect2 = hud.get_node("%TopBar").get_global_rect()
	var clock: Rect2 = hud.clock_bar.get_global_rect()
	check(mm.position.x < 30 and mm.end.y > bottom.position.y, "minimap bottom-left")
	check(card_r.end.x > vp.x - 40 and card_r.position.y > bottom.position.y, "command card bottom-right")
	check(centre.position.x >= mm.end.x and centre.end.x <= card_r.position.x, "selection info between minimap and card")
	check(top.end.x > vp.x - 30 and top.position.y < 5 and top.position.x > vp.x / 2.0, "resources top-right (%s)" % top)
	check(absf(clock.get_center().x - vp.x / 2.0) < 4 and clock.position.y < 5, "clock top-centre")
	check(not top.intersects(clock), "clock and resources apart")
	var avatar: Control = hud.hero_panel.get_node("Hero0")
	var av: Rect2 = avatar.get_global_rect()
	check(av.position.x < 20 and av.position.y >= top.position.y and av.end.y < bottom.position.y,
		"hero avatar on the left edge, between top and bottom bars (%s)" % av)
	check(av.size.x < 90 and hud.hero_panel.compact, "WC3-size avatar, not a wide card")
	check(bottom.size.y <= 250.5 and hud.get_node("%BottomBar").get_combined_minimum_size().y <= 250.0,
		"bottom HUD keeps 250 px with a hero selected (needs %.0f)" % hud.get_node("%BottomBar").get_combined_minimum_size().y)
	var row_min: float = hud.get_node("%BottomBar").get_child(0).get_combined_minimum_size().x
	check(row_min <= 1440.0, "bottom row fits 16:10 (needs %.0f of 1440 px)" % row_min)

	# --- Centre: hero info, mana, inventory 2x3 ---
	check(panel._name.text.contains("Queen") and panel._subtitle.text.begins_with("Level 1 hero"), "centre: name, level")
	check(panel._subtitle.text.contains("STR"), "centre: attributes (%s)" % panel._subtitle.text)
	check(panel._mana_bar.visible and panel._mana_text.text.contains("/"), "centre: mana bar with numbers")
	var chips: Dictionary = panel._chip_labels
	var hd = w.data.units[hero.type_id]
	check(chips["damage"].get_parsed_text().contains(hd.damage_type) and chips["damage"].get_parsed_text().contains("melee"),
		"damage chip: value, damage type, attack kind (%s)" % chips["damage"].get_parsed_text())
	check(chips["damage"].tooltip_text.contains("% vs Armored"), "damage tooltip: the damage table row")
	check(chips["armor"].get_parsed_text().contains(hd.armor_type), "armor chip shows the armor type (%s)" % chips["armor"].get_parsed_text())
	check(chips["armor"].tooltip_text.contains("× armor"), "armor tooltip: types taken and the formula")
	check(chips["dps"].visible and chips["range"].get_parsed_text() == "Range Melee", "DPS and 'Melee' range")
	check(panel._inventory.visible and panel._inventory.get_child_count() == 6 and panel._inventory.columns == 3,
		"centre: 2x3 hero inventory")
	check(panel._portrait_frame.get_global_rect().size.y >= 180, "centre: large portrait")

	# --- Spells: in the centre panel beside the stats; card has orders only ---
	var spells: Control = panel.spell_area
	var spell_r: Rect2 = bar.get_global_rect()
	var stats_r: Rect2 = panel._details.get_global_rect()
	var portrait_r: Rect2 = panel._portrait_frame.get_global_rect()
	check(bar.is_visible_in_tree() and panel.is_ancestor_of(bar) and spells.is_ancestor_of(bar),
		"spell buttons are children of the centre panel")
	check(centre.grow(0.5).encloses(spell_r), "spells inside the centre panel (%s in %s)" % [spell_r, centre])
	check(not spell_r.intersects(portrait_r) and not spell_r.intersects(stats_r) and spell_r.position.x >= stats_r.end.x,
		"spells beside the stats, clear of portrait and stats")
	check(not spell_r.intersects(card_r), "no spell over the command card")
	var hk: Array = []
	for i in 4:
		hk.append(bar._slots[i].hotkey)
	check(hk == ["Q", "W", "E", "R"], "hero spells Q W E R (%s)" % [hk])
	for i in bar._abilities.size():
		check(spell_r.grow(0.5).encloses(bar._slots[i].get_global_rect()), "spell %d (%s) laid out in the grid" % [i, bar._abilities[i]])
	var form_i: int = bar._abilities.find("queen_wing_buffet")
	check(form_i >= 0 and bar._slots[form_i].locked_level == 5 and bar._slots[form_i].is_visible_in_tree(),
		"hybrid-form spell shown greyed (Lv 5)")
	check(bar._learn[0].is_visible_in_tree() and bar._slots[0].get_global_rect().grow(0.5).encloses(bar._learn[0].get_global_rect()),
		"learn '+' badge sits on its spell")
	var keys := _keys(card)
	check(keys.get(0) == "M" and keys.get(1) == "S" and keys.get(2) == "H" and keys.get(3) == "A" and keys.get(4) == "P",
		"card orders fixed: M S H A / P (%s)" % [keys])
	check(card.visible_keys().all(func(k: Dictionary) -> bool:
		return not ["ability", "learn", "spellbook_page", "learn_page"].has(k["action"])), "nothing spell-related on the card")
	check(_unique(card), "no key twice on the hero card")

	# --- Tooltips: WC3 style with hotkey, description, costs ---
	var move_tip: String = card.get_child(0).tooltip_text
	check(move_tip.begins_with("Move (M)") and move_tip.contains("Order units"), "order tooltip: name, hotkey, what it does")
	var t: Control = card.get_child(0)._make_custom_tooltip(move_tip)
	check(t != null and t is PanelContainer, "rendered as a WC3-style panel")
	if t != null:
		t.free()

	# --- Hive: train on W ---
	var hive: Entity = d.first_of_kind(0, Entity.Kind.BUILDING, "ant_hive")
	g.selection.click(hive, false)
	await d.frames(2)
	keys = _keys(card)
	check(keys.get(0) == "W" and card.get_child(0).arg == "ant_worker", "Hive: Train Worker on W (%s)" % [keys])
	var tip: String = card.get_child(0).tooltip_text
	check(tip.contains("minerals") or tip.contains("food"), "train tooltip lists the cost (%s)" % tip.replace("\n", " | "))
	var queued: int = hive.production.size()
	w.add_resources(0, {"food": 500, "minerals": 500})
	card.refresh()
	await d.key(KEY_W)
	await d.sim_ticks(1)
	check(hive.production.size() == queued + 1, "W on the Hive card trains a worker")

	# --- Mixed selection: Tab swaps the card's spells ---
	var workers := d.ids_of(0, "ant_worker")
	var mixed: Array[Entity] = [hero]
	for id in workers.slice(0, 3):
		mixed.append(w.get_entity(id))
	g.selection.box(mixed, false)
	await d.frames(2)
	check(bar.is_visible_in_tree() and bar.shown_unit() == hero, "mixed selection, hero active: hero spells in the centre")
	await d.key(KEY_TAB)
	await d.frames(2)
	keys = _keys(card)
	check(keys.get(5) == "G" and keys.get(6) == "B" and keys.get(7) == "T", "Tab to workers: Gather G, Build B, Mutate T (%s)" % [keys])
	var worker_spells: bool = not g.AbilityOrders.bar_abilities(w, w.get_entity(workers[0])).is_empty()
	check(bar.is_visible_in_tree() == worker_spells, "the centre shows the workers' own spells, if they have any")
	check(_unique(card), "no key twice on the worker card")

	# --- F12 help: controls from the hotkey table, glossary from data ---
	await d.key(KEY_F12)
	await d.frames(2)
	var help = hud.help_panel
	check(help.is_open() and paused, "F12 opens the help and pauses the match")
	var controls: String = help.tab_text("Controls")
	check(controls.contains("M  Move") and controls.contains("T  Mutate menu") and controls.contains("F12"),
		"Controls lists the real keys")
	var glossary: String = help.tab_text("Glossary")
	for term in ["Mutation", "Supply", "Day and night", "Heroes", "Worker Ant", "Chitin Forge", "Spiderling",
			"Worker Ant → Soldier Ant", "Good against"]:
		check(glossary.contains(term), "glossary covers '%s'" % term)
	await d.key(KEY_ESCAPE)
	await d.frames(2)
	check(not help.is_open() and not paused, "Esc closes it and resumes")
	check(panel._portrait_frame.tooltip_text.length() > 20, "portrait tooltip explains the selection")

	print("\n%d checks, %d failed" % [checks, failures.size()])
	Engine.time_scale = 1.0
	quit(0 if failures.is_empty() else 1)


func _keys(card) -> Dictionary:
	var out := {}
	for k: Dictionary in card.visible_keys():
		out[k["slot"]] = k["key"]
	return out


func _unique(card) -> bool:
	var seen := {}
	for k: Dictionary in card.visible_keys():
		if seen.has(k["key"]):
			return false
		seen[k["key"]] = true
	return true


func _visible_action(card, action: String) -> int:
	return card.get_children().filter(func(b) -> bool: return b.visible and b.action == action).size()
