## Every command-card icon of every race shows its tag (card_tags.gd),
## headless, at 1280x720 and 1920x1080: the Basic and Advanced build pages
## of each race's builder, the card of each of its buildings (train,
## mutate, research, tier upgrade), each unit's Evolve page and spell slots.
## A tagged slot must carry a tag whose pill lies inside the icon art (its
## top-right corner), clear of the hotkey badge and above the cost row.
##   godot --headless --path client -s res://tests/card_tags_flow_test.gd
## Exits 0 on success, 1 on any failed check.
extends SceneTree

const Driver = preload("scenario_driver.gd")
const Fixed = preload("res://sim/fixed.gd")
const GameData = preload("res://sim/game_data.gd")
const CardTags = preload("res://scripts/ui/card_tags.gd")

const SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1920, 1080)]
const TAGGED := ["build", "train", "mutate", "building_mutate", "research", "base_upgrade", "learn"]

var d: Driver
var failures: Array[String] = []
var checks := 0
var tagged := 0
var spells := 0


func _init() -> void:
	_run.call_deferred()
	create_timer(600.0, true, false, true).timeout.connect(func() -> void:
		print("TIMEOUT: card tags flow test did not finish")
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
	var data: GameData = d.game.world.data
	for s in SIZES:
		root.size = s
		await d.frames(3)
		var slot := 0
		for f: String in _factions(data):
			var before := tagged
			for u: String in _units_of(data, f):
				await _check_unit(u, slot, s)
				slot += 1
			for b: String in _buildings_of(data, f):
				await _check_building(b, slot, s)
				slot += 1
			check(tagged > before, "%s at %s: tagged icons were checked (%d)" % [f, s, tagged - before])
	check(spells > 0, "spell slots were checked (%d)" % spells)
	print("\n%d checks (%d tagged icons, %d spells), %d failed" % [checks, tagged, spells, failures.size()])
	await d.shutdown()
	quit(0 if failures.is_empty() else 1)


func _factions(data: GameData) -> Array[String]:
	var out: Array[String] = []
	for u: String in data.units:
		var f: String = data.units[u].faction
		if not f.is_empty() and not out.has(f) and not data.buildable_by(u).is_empty():
			out.append(f)
	out.sort()
	return out


func _units_of(data: GameData, f: String) -> Array[String]:
	var out: Array[String] = []
	for u: String in data.units:
		if data.units[u].faction == f:
			out.append(u)
	out.sort()
	return out


func _buildings_of(data: GameData, f: String) -> Array[String]:
	var out: Array[String] = []
	for b: String in data.buildings:
		if data.buildings[b].faction == f:
			out.append(b)
	out.sort()
	return out


func _at(i: int) -> Vector2i:
	return Vector2i(Fixed.from_float(-50.0 + (i % 20) * 5.0), Fixed.from_float(-50.0 + (i / 20 % 20) * 5.0))


func _check_unit(type_id: String, i: int, s: Vector2i) -> void:
	var g := d.game
	var e = g.world.spawn_unit(type_id, 0, _at(i))
	g.selection.click(e, false)
	await d.frames(2)
	var card = g.hud.command_card
	_check_card("%s at %s" % [type_id, s])
	for page in ["build", "mutate"]:
		card._page = page
		card._build_tab = 0
		card.refresh()
		_check_card("%s %s page at %s" % [type_id, page, s])
		if page == "build" and card.get_children().any(func(b) -> bool: return b.visible and b.action == "build_tab"):
			card._build_tab = 1
			card.refresh()
			_check_card("%s Advanced page at %s" % [type_id, s])
	card.show_main_page()
	await d.frames(1)
	for sl in g.hud.ability_bar._slots:
		if sl.visible and not sl.ability_id.is_empty():
			spells += 1
			var r: Rect2 = CardTags.pill_rect(sl.tag, sl.icon_rect(), 18.0 if not sl.hotkey.is_empty() else 0.0)
			check(not sl.tag.is_empty(), "%s spell %s has a tag" % [type_id, sl.ability_id])
			check(sl.icon_rect().encloses(r), "%s spell %s tag inside its icon art (%s)" % [type_id, sl.ability_id, r])
			check(sl.hotkey.is_empty() or not r.intersects(Rect2(3, 3, 15, 15)), "%s spell %s tag clear of the key" % [type_id, sl.ability_id])


func _check_building(type_id: String, i: int, s: Vector2i) -> void:
	var g := d.game
	var e = g.world.spawn_building(type_id, 0, _at(i))
	g.selection.click(e, false)
	await d.frames(2)
	_check_card("%s at %s" % [type_id, s])


func _check_card(label: String) -> void:
	for b in d.game.hud.command_card.get_children():
		if not b.visible or not TAGGED.has(b.action):
			continue
		tagged += 1
		var tag := str(b.get_meta("tag", ""))
		var r: Rect2 = b.tag_rect()
		var what := "%s: %s %s" % [label, b.action, b.arg]
		check(not tag.is_empty(), "%s has a tag" % what)
		check(b.icon_rect().encloses(r) and b.size.x >= 40.0, "%s tag %s inside the icon art %s (%s)" % [what, tag, b.icon_rect(), r])
		check(not r.intersects(Rect2(3, 3, b.hotkey_width(), 15)), "%s tag clear of the hotkey %s" % [what, b.hotkey])
		check(b.cost.is_empty() or r.end.y < b.size.y - 31.0, "%s tag above the cost row" % what)
