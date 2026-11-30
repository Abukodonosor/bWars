## B menu fits the screen, headless: for every race's builder, B opens the
## Basic page and Tab the Advanced page (build_menu.gd) at 1280x720 and
## 1920x1080. The command card frame must lie inside the viewport, clear of
## the minimap and centre frames, and every slot (buildings, Tab, Back)
## must sit wholly inside the frame, so no row is clipped. A tab may not
## hold more buildings than the card has slots (they would be dropped).
## Also: with a non-unit selected (resource node) B leaves the card whole.
##   godot --headless --path client -s res://tests/build_menu_fit_test.gd
## Exits 0 on success, 1 on any failed check.
extends SceneTree

const Driver = preload("scenario_driver.gd")
const Fixed = preload("res://sim/fixed.gd")
const Entity = preload("res://sim/entity.gd")
const BuildMenu = preload("res://scripts/ui/build_menu.gd")
const GameData = preload("res://sim/game_data.gd")

const SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1920, 1080)]

var d: Driver
var failures: Array[String] = []
var checks := 0


func _init() -> void:
	_run.call_deferred()
	create_timer(180.0, true, false, true).timeout.connect(func() -> void:
		print("TIMEOUT: build menu fit test did not finish")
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
	var base: Vector2 = g.BASES[0]
	var units: Array = []
	var x := 0
	for worker: String in _workers(w.data):
		units.append(w.spawn_unit(worker, 0, Vector2i(Fixed.from_float(base.x + 2 + x), Fixed.from_float(base.y + 8))))
		x += 1
	for s in SIZES:
		root.size = s
		await d.frames(3)
		for e in units:
			for tab in BuildMenu.TABS.size():
				await _check_page(e, tab, "%s %s at %s" % [e.type_id, BuildMenu.TABS[tab], s])
		await _check_non_unit(s)
	print("\n%d checks, %d failed" % [checks, failures.size()])
	await d.shutdown()
	quit(0 if failures.is_empty() else 1)


## One builder unit per faction (the first in id order that builds).
func _workers(data: GameData) -> Array[String]:
	var out: Array[String] = []
	var seen := {}
	var ids: Array = data.units.keys()
	ids.sort()
	for u: String in ids:
		var f: String = data.units[u].faction
		if not seen.has(f) and not data.heroes.has(u) and not data.buildable_by(u).is_empty():
			seen[f] = true
			out.append(u)
	check(out.size() >= 7, "a builder for every race (%s)" % [out])
	return out


func _check_page(e, tab: int, label: String) -> void:
	var g := d.game
	var card = g.hud.command_card
	g.selection.click(e, false)
	await d.frames(2)
	await d.key(KEY_B)
	await d.frames(2)
	if tab == 1:
		var slot = d.card_slot("build_tab")
		check(slot != null, "%s: Tab slot on the Basic page" % label)
		if slot != null:
			await d.click(slot)
			await d.frames(2)
	check(card.page() == "build", "%s: build page open" % label)
	var all: Array[GameData.BuildingDef] = card._buildable()
	var want := BuildMenu.on_tab(all, tab).size()
	check(want <= BuildMenu.PER_TAB, "%s: %d buildings fit the %d slots" % [label, want, BuildMenu.PER_TAB])
	var built: Array = card.get_children().filter(func(b) -> bool: return b.visible and b.action == "build")
	check(built.size() == mini(want, BuildMenu.PER_TAB), "%s: one slot per building (%d of %d)" % [label, built.size(), want])
	_check_card(label)
	await d.key(KEY_ESCAPE)
	await d.frames(2)


## Card frame inside the screen and clear of the other frames; every
## visible slot wholly inside the frame (nothing clipped at the bottom).
func _check_card(label: String) -> void:
	var hud = d.game.hud
	var vp := root.get_visible_rect()
	var frame: Rect2 = hud.get_node("%CardFrame").get_global_rect()
	check(vp.encloses(frame), "%s: card frame %s inside viewport %s" % [label, frame, vp.size])
	for f: String in ["%MinimapFrame", "%SelectionFrame", "%TopBar"]:
		var r: Rect2 = hud.get_node(f).get_global_rect()
		check(not frame.intersects(r), "%s: card frame clear of %s" % [label, f])
	for b in hud.command_card.get_children():
		if b.visible:
			var r: Rect2 = b.get_global_rect()
			check(frame.encloses(r) and r.size.y >= 40.0, "%s: %s %s inside frame %s" % [label, b.name, r, frame])


func _check_non_unit(s: Vector2i) -> void:
	var g := d.game
	var res: Entity = d.first_of_kind(-1, Entity.Kind.RESOURCE)
	if res == null:
		for e in g.world.entities():
			if e.kind == Entity.Kind.RESOURCE:
				res = e
				break
	check(res != null, "a resource node to select")
	if res == null:
		return
	g.selection.click(res, false)
	await d.frames(2)
	await d.key(KEY_B)
	await d.frames(2)
	var label := "resource selected at %s" % s
	check(g.hud.command_card.page() != "build", "%s: B does not open a build page" % label)
	_check_card(label)
