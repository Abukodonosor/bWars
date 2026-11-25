## HUD layout with the spell book docked in the centre info panel: the
## ability row sits under the selection's name/stats, inside the centre
## panel, clear of the portrait and the command card; the bottom HUD keeps
## its 250 px height and fits a 16:10 screen (the project lays the HUD out
## in 900 px-tall virtual pixels, so a wider or narrower window only changes
## the width: 1440 for 16:10). The command card keeps only basic orders;
## hotkeys reach both.
##   godot --headless --path client -s res://tests/hud_layout_test.gd
## Exits 0 on success, 1 on any failed check.
extends SceneTree

const Driver = preload("scenario_driver.gd")
const Entity = preload("res://sim/entity.gd")
const Fixed = preload("res://sim/fixed.gd")

## Command card actions that are basic orders (or open their sub-pages).
const BASIC := ["move", "stop", "hold", "attack", "patrol", "gather", "build_page", "mutate_page",
	"burrow", "unburrow", ""]

var d: Driver
var failures: Array[String] = []
var checks := 0


func _init() -> void:
	_run.call_deferred()
	create_timer(120.0).timeout.connect(func() -> void:
		print("TIMEOUT: HUD layout test did not finish")
		quit(1))


func check(cond: bool, msg: String) -> void:
	checks += 1
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond:
		failures.append(msg)


func _run() -> void:
	root.size = Vector2i(1600, 900)
	d = Driver.new(self)
	await d.start()
	Engine.time_scale = 0.0
	var g := d.game
	var w = g.world
	var base: Vector2 = g.BASES[0]
	var home := base + Vector2(2, 8)
	var hero: Entity = w.spawn_unit("hero_queen_ant", 0, Vector2i(Fixed.from_float(home.x), Fixed.from_float(home.y)))
	g.selection.click(hero, false)
	await d.frames(4)
	var bar: Control = g.hud.ability_bar
	var panel: Control = g.hud.selection_panel

	_check_layout(g, bar, panel, "hero, skill point to spend")

	# --- Contents: name/level/attributes above, the spell book below ---
	check(panel._name.text == "Queen Ant" or panel._name.text.contains("Queen"), "centre shows the hero's name (%s)" % panel._name.text)
	check(panel._subtitle.text.begins_with("Level 1 hero") and panel._subtitle.text.contains("XP"), "and its level and XP (%s)" % panel._subtitle.text)
	check(panel._subtitle.text.contains("STR 22*") and panel._subtitle.text.contains("INT"), "and its attributes, primary marked (%s)" % panel._subtitle.text)
	check(panel._stats.text.contains("Mana 300 / 300"), "and its mana (%s)" % panel._stats.text)
	# Energy pools (worker healers) are labelled Energy, not Mana.
	var wdef = w.data.units["ant_worker"]
	if "energy" in wdef:
		var worker: Entity = w.get_entity(d.ids_of(0, "ant_worker")[0])
		var was = wdef.energy
		wdef.energy = true
		g.selection.click(worker, false)
		await d.frames(2)
		check(w.abilities.max_mana(worker) <= 0 or panel._stats.text.contains("Energy"),
			"an energy pool reads 'Energy' (%s)" % panel._stats.text)
		wdef.energy = was
		g.selection.click(hero, false)
		await d.frames(2)
	var hk: Array = []
	for i in 4:
		hk.append(bar._slots[i].hotkey)
	check(hk == ["Q", "W", "E", "R"], "ability row: Q W E R (%s)" % [hk])
	var form_slot: int = bar._abilities.find("queen_wing_buffet")
	check(form_slot >= 0 and bar._slots[form_slot].locked_level == 5 and bar._slots[form_slot].visible,
		"hybrid-form ability (Wing Buffet) shown greyed: unlocks at level 5")
	check(bar._learn[0].visible, "learn '+' shown for an unspent skill point")
	check(bar._points.visible and bar._points.text.begins_with("+1"), "skill-point badge (%s)" % bar._points.text)

	# --- The command card keeps the basic orders only ---
	var card_actions: Array = []
	for b in g.hud.command_card.get_children():
		if b.visible and not b.action.is_empty():
			card_actions.append(b.action)
	check(card_actions.all(func(a: String) -> bool: return BASIC.has(a)), "command card: basic orders only (%s)" % [card_actions])
	check(card_actions.has("move") and card_actions.has("stop") and card_actions.has("attack") and card_actions.has("hold")
		and card_actions.has("patrol"), "with Move, Stop, Attack, Hold, Patrol")

	# --- Hotkeys reach both: Ctrl+Q learns (spell book), S stops (card) ---
	await d.key(KEY_Q, true)
	await d.sim_ticks(1)
	check(w.abilities.level_of(hero, "queen_lay_eggs") == 1, "Ctrl+Q learns from the docked spell book")
	g.selection.click(hero, false)
	await d.click(d.screen_of_ground(Vector3(home.x + 5, 0, home.y)), MOUSE_BUTTON_RIGHT)
	await d.sim_ticks(1)
	await d.key(KEY_S)
	await d.sim_ticks(1)
	check(hero.order == Entity.Order.IDLE, "S on the command card still stops the hero")
	await d.key(KEY_Q)
	check(g.ability_input.is_active(), "Q casts from the spell book (targeting armed)")
	await d.key(KEY_ESCAPE)

	# --- Mixed selection: the active subgroup (Tab) decides the spell book ---
	var workers := d.ids_of(0, "ant_worker")
	var mixed: Array[Entity] = [hero]
	for id in workers.slice(0, 3):
		mixed.append(w.get_entity(id))
	g.selection.box(mixed, false)
	await d.frames(3)
	check(bar.visible and bar.shown_unit() == hero, "mixed selection, hero subgroup active: hero's spell book")
	check(not panel._group_box.visible or panel._group_box.get_global_rect().end.y <= bar.get_global_rect().position.y + 1,
		"group tiles sit above the spell book")
	_check_layout(g, bar, panel, "mixed selection")
	await d.key(KEY_TAB)
	await d.frames(3)
	var worker_casts: bool = not g.AbilityOrders.bar_abilities(w, w.get_entity(workers[0])).is_empty()
	if worker_casts:
		check(bar.visible and bar.shown_unit() != null and bar.shown_unit().type_id == "ant_worker",
			"Tab to the workers: the workers' own spell book (e.g. healing)")
	else:
		check(not bar.visible, "Tab to the workers: no spell book (workers cast nothing)")
	check(g.hud.command_card.get_children().any(func(b) -> bool: return b.visible and b.action == "gather"),
		"and the card shows the workers' orders (Gather)")
	await d.key(KEY_TAB)
	await d.frames(3)
	check(bar.visible and bar.shown_unit() == hero, "Tab back: the hero's spell book again")

	print("\n%d checks, %d failed" % [checks, failures.size()])
	Engine.time_scale = 1.0
	quit(0 if failures.is_empty() else 1)


func _check_layout(g: Node, bar: Control, panel: Control, label: String) -> void:
	var centre: Control = panel.get_parent().get_parent()   # SelectionFrame
	var bottom: Rect2 = g.hud.get_node("%BottomBar").get_global_rect()
	var bar_r := bar.get_global_rect()
	var portrait: Rect2 = panel._portrait_frame.get_global_rect()
	var card: Rect2 = g.hud.command_card.get_parent().get_global_rect()   # CardFrame
	var details: Rect2 = panel._details.get_global_rect() if panel._details.visible else panel._group_box.get_global_rect()
	check(bar.visible and centre.is_ancestor_of(bar), "[%s] the spell book is docked in the centre panel" % label)
	check(centre.get_global_rect().grow(0.5).encloses(bar_r), "[%s] ...and fits inside it (%s in %s)" % [label, bar_r, centre.get_global_rect()])
	check(bottom.grow(0.5).encloses(centre.get_global_rect()), "[%s] the centre panel stays inside the bottom HUD (%s in %s)" % [
		label, centre.get_global_rect(), bottom])
	check(not bar_r.intersects(portrait), "[%s] the spell book does not overlap the portrait" % label)
	check(not bar_r.intersects(card), "[%s] ...nor the command card" % label)
	check(bar_r.position.y >= details.end.y - 0.5, "[%s] it sits under the name/stats (%.0f >= %.0f)" % [label, bar_r.position.y, details.end.y])
	var bottom_node: Control = g.hud.get_node("%BottomBar")
	check(bottom.size.y <= 250.5 and bottom_node.get_combined_minimum_size().y <= 250.0,
		"[%s] the bottom HUD keeps its 250 px height (%.0f, needs %.0f)" % [label, bottom.size.y, bottom_node.get_combined_minimum_size().y])
	var row_min: float = bottom_node.get_child(0).get_combined_minimum_size().x
	check(row_min <= 1440.0, "[%s] the bottom row fits a 16:10 screen (needs %.0f of 1440 px)" % [label, row_min])
	var last_slot: Control = bar._slots[bar._abilities.size() - 1]
	check(bar_r.grow(0.5).encloses(last_slot.get_global_rect()) and last_slot.get_global_rect().end.x <= card.position.x,
		"[%s] every ability slot is on screen in the row, left of the card" % label)
