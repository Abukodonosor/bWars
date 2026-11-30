## Group selection keeps the solo stat block, headless, at 1280x720 and
## 1920x1080 (selection_panel.gd): one worker, then a mixed group (worker,
## soldier, ranged spitter), then a group with a hero. Each shows the same
## stat chips (damage with attack type, range text, DPS, armor, speed,
## supply) non-empty; the group's differing values read as ranges; the
## focused unit's name says "×N"; the portrait row has one tile per unit;
## every visible part of the panel lies inside its frame (nothing clipped,
## no long single text line); spell buttons are large (>= 52 px) and inside
## the frame. Clicking a unit's tile selects just that unit.
##   godot --headless --path client -s res://tests/group_stats_test.gd
extends SceneTree

const Driver = preload("scenario_driver.gd")
const Fixed = preload("res://sim/fixed.gd")

const SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(1440, 900)]
const CHIPS := ["damage", "range", "dps", "armor", "speed", "supply"]

var d: Driver
var failures: Array[String] = []
var checks := 0


func _init() -> void:
	_run.call_deferred()
	create_timer(180.0, true, false, true).timeout.connect(func() -> void:
		print("TIMEOUT: group stats test did not finish")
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
	var b: Vector2 = g.BASES[0]
	var units: Array = []
	for i in 3:
		var t: String = ["ant_worker", "ant_soldier", "ant_spitter"][i]
		units.append(w.spawn_unit(t, 0, Vector2i(Fixed.from_float(b.x + i * 2), Fixed.from_float(b.y + 8))))
	var hero = w.spawn_unit("hero_queen_ant", 0, Vector2i(Fixed.from_float(b.x + 8), Fixed.from_float(b.y + 8)))
	for s in SIZES:
		root.size = s
		await d.frames(3)
		await _select([units[0]])
		_check_block("one worker at %s" % s, 1)
		await _select(units)
		_check_block("worker + soldier + spitter at %s" % s, 3)
		var c: Dictionary = g.hud.selection_panel._details._chip_labels
		check(c["damage"].text.contains("-"), "mixed damage reads as a range (%s)" % c["damage"].text)
		check(c["range"].text.begins_with("Melee-"), "mixed range reads Melee-N (%s)" % c["range"].text)
		await _select([hero, units[0], units[1]])
		_check_block("hero group at %s" % s, 3)
		var sub: String = g.hud.selection_panel._details._subtitle.text
		check(sub.contains("STR") and sub.contains("AGI"), "hero attributes in the group block (%s)" % sub)
	# Click a unit's tile: just that unit, solo stats.
	await _select(units)
	var grid = g.hud.selection_panel._grid
	var tile: Control = null
	for t in grid._grid.get_children():
		if t.visible and (t.get_meta("ids") as Array).has(units[2].id):
			tile = t
	check(tile != null, "the spitter has a tile")
	if tile != null:
		await d.click(tile.get_global_rect().get_center())
		await d.frames(3)
		check(g.selection.ids == ([units[2].id] as Array[int]), "clicking its tile selects just that unit")
		_check_block("after the tile click", 1)
	print("\n%d checks, %d failed" % [checks, failures.size()])
	await d.shutdown()
	quit(0 if failures.is_empty() else 1)


func _select(list: Array) -> void:
	var ids: Array[int] = []
	for e in list:
		ids.append(e.id)
	d.game.selection._replace_ids(ids)
	await d.frames(4)


func _check_block(label: String, n: int) -> void:
	var hud = d.game.hud
	var p = hud.selection_panel
	var det = p._details
	check(det.visible and det.chips.visible, "%s: the solo stat block is shown" % label)
	for k: String in CHIPS:
		var chip: RichTextLabel = det._chip_labels[k]
		check(chip.is_visible_in_tree() and not chip.get_parsed_text().strip_edges().is_empty(),
			"%s: %s chip '%s'" % [label, k, chip.get_parsed_text()])
	check(det._chip_labels["damage"].get_parsed_text().contains("melee") or det._chip_labels["damage"].get_parsed_text().contains("ranged"),
		"%s: damage chip names the attack type" % label)
	if n > 1:
		check(det._name.text.ends_with("×%d" % n), "%s: name says ×%d (%s)" % [label, n, det._name.text])
		var tiles: Array = p._grid._grid.get_children().filter(func(t) -> bool: return t.visible)
		check(p._grid.visible and tiles.size() == n, "%s: %d portrait tiles (%d)" % [label, n, tiles.size()])
	var frame: Rect2 = hud.get_node("%SelectionFrame").get_global_rect()
	var vp := root.get_visible_rect()
	check(vp.encloses(frame), "%s: frame inside the screen" % label)
	var bad: Array[String] = []
	_outside(p, frame.grow(1.0), bad)
	check(bad.is_empty(), "%s: everything inside the frame %s" % [label, bad.slice(0, 3)])
	var slot: Control = hud.ability_bar._slots[0]
	check(slot.size.x >= 52.0 and frame.encloses(slot.get_global_rect()), "%s: spell button %s large and inside" % [label, slot.size])


func _outside(n: Node, frame: Rect2, out: Array[String]) -> void:
	if n is Control:
		var c := n as Control
		if not c.is_visible_in_tree():
			return
		var r := c.get_global_rect()
		if r.size.x > 0.0 and r.size.y > 0.0 and not frame.encloses(r):
			out.append("%s %s" % [c.name, r])
	for k in n.get_children():
		_outside(k, frame, out)
