## WC3 HUD layout, headless: minimap bottom-left, selection info centre,
## command card bottom-right, spells in their own strip under the centre stats, hero avatars down
## the left edge, resources top-right, clock top-centre; nothing overlaps,
## the bottom HUD frames share one height (hud_layout.gd) and fits 16:10 (the HUD is laid out in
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

	# --- Frames: WC3 corners and a narrower centre panel ---
	await d.frames(2)
	var mm_frame: Rect2 = hud.get_node("%MinimapFrame").get_global_rect()
	var centre_frame: Rect2 = hud.get_node("%SelectionFrame").get_global_rect()
	var card_frame: Rect2 = hud.get_node("%CardFrame").get_global_rect()
	var mm: Rect2 = hud.minimap.get_global_rect()
	var centre: Rect2 = panel.get_global_rect()
	var card_r: Rect2 = card.get_global_rect()
	var top: Rect2 = hud.get_node("%TopBar").get_global_rect()
	var clock: Rect2 = hud.clock_bar.get_global_rect()
	check(mm_frame.position.x < 20 and mm_frame.end.y > vp.y - 20 and mm_frame.encloses(mm), "minimap frame in the bottom-left corner")
	check(card_frame.end.x > vp.x - 20 and card_frame.end.y > vp.y - 20 and card_frame.encloses(card_r), "command card frame in the bottom-right corner")
	var mid := (mm_frame.end.x + card_frame.position.x) / 2.0
	check(absf(centre_frame.get_center().x - mid) < 4.0 and centre_frame.end.y > vp.y - 20, "centre frame centred between minimap and card")
	var share: float = centre_frame.size.x / vp.x
	check(share >= 0.3 and share <= 0.46, "centre frame capped at ~45%% of the width (%.0f%%)" % (share * 100.0))
	for r: Rect2 in [centre_frame, card_frame]:
		check(absf(r.position.y - mm_frame.position.y) < 1.0 and absf(r.end.y - mm_frame.end.y) < 1.0, "frames share top and bottom edges (%s)" % r)
	check(card_frame.end.x <= vp.x and absf(mm.size.x - mm.size.y) < 1.0, "card inside the screen, minimap square")
	check(centre_frame.position.x > mm_frame.end.x and centre_frame.end.x < card_frame.position.x,
		"frames do not overlap; gaps between them")
	for r: Rect2 in [mm_frame, centre_frame, card_frame]:
		check(r.size.x < vp.x * 0.7 and r.size.y <= 250.5, "no frame spans the screen or is taller than 250 px (%s)" % r)
	check(centre_frame.encloses(centre), "selection info inside the centre frame (%s in %s)" % [centre, centre_frame])
	var buttons: Control = hud.get_node("%MinimapButtons")
	check(buttons != null and mm_frame.encloses(buttons.get_global_rect()) and buttons.custom_minimum_size.x >= 24,
		"room on the minimap frame for map buttons (fog-of-war eye)")
	var need: float = hud.get_node("%MinimapFrame").get_combined_minimum_size().x + hud.get_node("%SelectionFrame").get_combined_minimum_size().x \
		+ hud.get_node("%CardFrame").get_combined_minimum_size().x + 16 + 2 * hud.FRAME_GAP
	check(need <= 1440.0, "the three frames fit a 16:10 screen (need %.0f of 1440 px)" % need)
	check(top.end.x > vp.x - 30 and top.position.y < 5 and top.position.x > vp.x / 2.0, "resources top-right (%s)" % top)
	check(absf(clock.get_center().x - vp.x / 2.0) < 4 and clock.position.y < 5, "clock top-centre")
	check(not top.intersects(clock), "clock and resources apart")
	var avatar: Control = hud.hero_panel.get_node("Hero0")
	var av: Rect2 = avatar.get_global_rect()
	check(av.position.x < 20 and av.position.y >= top.position.y and av.end.y < mm_frame.position.y,
		"hero avatar on the left edge, above the minimap (%s)" % av)
	check(av.size.x < 90 and hud.hero_panel.compact, "WC3-size avatar, not a wide card")

	# --- Centre: hero info, mana, stats; no inventory ---
	check(panel._details._name.text.contains("Queen") and panel._details._subtitle.text.begins_with("Level 1 ") and panel._details._subtitle.text.contains(" hero"), "centre: name, level, role")
	check(panel._details._subtitle.text.contains("STR"), "centre: attributes (%s)" % panel._details._subtitle.text)
	check(panel._details._mana_bar.visible and panel._details._mana_text.text.contains("/"), "centre: mana bar with numbers")
	var chips: Dictionary = panel._details._chip_labels
	var hd = w.data.units[hero.type_id]
	check(chips["damage"].get_parsed_text().contains(hd.damage_type) and chips["damage"].get_parsed_text().contains("melee"),
		"damage chip: value, damage type, attack kind (%s)" % chips["damage"].get_parsed_text())
	check(chips["damage"].tooltip_text.contains("% vs Armored"), "damage tooltip: the damage table row")
	check(chips["armor"].get_parsed_text().contains(hd.armor_type), "armor chip shows the armor type (%s)" % chips["armor"].get_parsed_text())
	check(chips["armor"].tooltip_text.contains("× armor"), "armor tooltip: types taken and the formula")
	check(chips["dps"].visible and chips["range"].get_parsed_text() == "Melee", "DPS and 'Melee' range")
	check(panel.find_child("Inventory", true, false) == null and not "_inventory" in panel, "no inventory slots (loot is picked up, not carried)")
	check(panel._portrait.get_global_rect().size.y >= 70, "centre: portrait fills the top row")

	# --- Spells: own strip under the stats, full panel width; card has orders only ---
	var spells: Control = panel.spell_area
	var spell_r: Rect2 = bar.get_global_rect()
	var stats_r: Rect2 = panel._details.get_global_rect()
	var portrait_r: Rect2 = panel._portrait.get_global_rect()
	check(bar.is_visible_in_tree() and panel.is_ancestor_of(bar) and spells.is_ancestor_of(bar),
		"spell buttons are children of the centre panel")
	check(centre.grow(0.5).encloses(spell_r), "spells inside the centre panel (%s in %s)" % [spell_r, centre])
	check(not spell_r.intersects(portrait_r) and not spell_r.intersects(stats_r) and spell_r.position.y >= stats_r.end.y,
		"spells under the stats, clear of portrait and stats")
	check(bar._slots[0].get_global_rect().size.x >= 40, "spell buttons stay big (%s)" % bar._slots[0].get_global_rect().size)
	check(not spell_r.intersects(card_r), "no spell over the command card (%s vs %s)" % [spell_r, card_r])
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
	await d.frames(2)
	# Evolutions live in the Evolve side panel (E), not the centre panel.
	check(panel.find_child("Evolutions", true, false) == null, "no evolutions row in the centre panel")
	var ep = g.evolve_panel
	ep.set_open(true)
	await d.frames(12)
	var nodes: Array = ep._pool.filter(func(n) -> bool: return n.visible and n.node.get("state", "") != "current")
	check(ep.is_open() and nodes.size() > 0, "E panel: the workers' tree lists their evolutions (%d)" % nodes.size())
	check(nodes.all(func(n) -> bool: return not n.tooltip_text.is_empty()), "each node has a tooltip")
	var locked: Array = nodes.filter(func(n) -> bool: return n.node["state"] != "ready")
	if not locked.is_empty():
		check(not str(locked[0].node["why"]).is_empty(), "a locked node says why (%s)" % locked[0].node["why"])
	ep.set_open(false)
	await d.frames(12)
	# A big group: every worker counts as a caster, wherever it sits in the selection.
	var army: Array[Entity] = [hero]
	for i in 20:
		army.append(w.spawn_unit("ant_worker", 0, Vector2i(Fixed.from_float(home.x + i % 5), Fixed.from_float(home.y + 3 + i / 5))))
	g.selection.box(army, false)
	await d.frames(2)
	await d.key(KEY_TAB)
	await d.frames(3)
	var spit: int = bar._abilities.find("ant_healing_spit")
	check(spit >= 0 and bar._slots[spit].caster_count == 20, "21 selected, Tab to workers: Healing Spit for all 20 (%s)" % [bar._abilities])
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
	check(panel._portrait.tooltip_text.length() > 20, "portrait tooltip explains the selection")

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
