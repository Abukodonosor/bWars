## Icon set coverage and icon_library.gd behaviour. Headless, no scene tree:
## every data id (units, buildings, heroes and forms, abilities, mutations),
## every command card order and every buff the abilities can apply has an
## icon; every file loads as a texture of the right size; two ids never share
## a file; unknown ids get a procedural icon.
extends "res://sim/tests/test_case.gd"

const IconLibrary = preload("res://scripts/ui/icon_library.gd")
const DataLoader = preload("res://sim/data_loader.gd")
const Hotkeys = preload("res://scripts/ui/hotkeys.gd")

const BUFF_EFFECTS: Array[String] = ["stat_mod", "dot", "hot", "stun", "root", "ground_flyer", "reveal", "stealth", "burrow"]


func _data():
	var data = DataLoader.load_dir(DataLoader.default_data_dir())
	check(data.errors.is_empty(), "data loads cleanly: %s" % ", ".join(data.errors))
	return data


func _expect(id: String, kind: String) -> void:
	check(IconLibrary.has_icon(id, kind), "%s has a %s icon (kind is '%s')" % [id, kind, IconLibrary.kind_of(id)])


func test_every_data_id_has_an_icon() -> void:
	var data = _data()
	for id: String in data.units:
		_expect(id, "heroes" if data.heroes.has(id) else "units")
	for id: String in data.buildings:
		_expect(id, "buildings")
	for id: String in data.heroes:
		for form: Dictionary in data.heroes[id].forms:
			_expect(str(form["id"]), "heroes")
	for id: String in data.abilities:
		_expect(id, "abilities")
	for id: String in data.mutations:
		_expect(id, "mutations")
	for r in ["food", "minerals", "supply", "time"]:
		_expect(r, "resources")


func test_every_hotkey_order_has_an_icon() -> void:
	for action: String in Hotkeys.ORDERS:
		_expect(action, "orders")
	for action in ["spellbook_page", "learn_page", "back"]:
		_expect(action, "orders")


func test_every_buff_an_ability_applies_has_an_icon() -> void:
	var data = _data()
	var seen := 0
	for a in data.abilities.values():
		for e in a.effects:
			if not BUFF_EFFECTS.has(e.type):
				continue
			var delta: int = e.mul_pct - 100 + e.add_milli
			var bid := IconLibrary.buff_icon_id(e.type, e.stat, delta, a.id)
			check(IconLibrary.has_icon(bid, "buffs"), "%s (%s %s %d) -> buff icon %s" % [a.id, e.type, e.stat, delta, bid])
			seen += 1
	check(seen > 10, "abilities apply buffs (%d)" % seen)
	check_eq(IconLibrary.buff_icon_id("stat_mod", "speed", -40), "slow", "slow")
	check_eq(IconLibrary.buff_icon_id("stat_mod", "speed", 12), "haste", "haste")
	check_eq(IconLibrary.buff_icon_id("dot", "", 0, "red_burning_venom"), "burn", "burn dot")
	check_eq(IconLibrary.buff_icon_id("dot", "", 0, "spider_neurotoxin"), "poison", "poison dot")
	check_eq(IconLibrary.buff_icon_id("hot", "", 0, "ant_nurse_spit"), "regen_up", "heal over time")


func test_every_file_loads_at_the_right_size() -> void:
	var files := {}
	for id in IconLibrary.ids():
		var e := IconLibrary.entry(id)
		var paths: Array = [IconLibrary.ROOT + str(e["file"])]
		for st: String in e["states"]:
			paths.append(IconLibrary.ROOT + str(e["states"][st]))
		for path: String in paths:
			check(not files.has(path), "%s: file %s also used by %s" % [id, path, files.get(path, "")])
			files[path] = id
			check(FileAccess.file_exists(path), "%s exists" % path)
		for st in IconLibrary.STATES:
			var t := IconLibrary.icon(id, "", st)
			check(t is Texture2D and t.get_size() == Vector2(128, 128), "%s/%s is a 128 px texture" % [id, st])
		var small := IconLibrary.icon_sized(id, "", "normal", 60)
		check(small.get_size() == Vector2(60, 60), "%s at 60 px" % id)
		if e.has("minimap"):
			check(IconLibrary.minimap(id).get_size() == Vector2(32, 32), "%s minimap is 32 px" % id)
	check(files.size() > 400, "the set has files (%d)" % files.size())


func test_ids_never_share_a_picture() -> void:
	var hashes := {}
	for id in IconLibrary.ids():
		var text := FileAccess.get_file_as_string(IconLibrary.path_of(id))
		var h := text.sha256_text()
		check(not hashes.has(h), "%s and %s are the same picture" % [id, hashes.get(h, "")])
		hashes[h] = id


func test_unknown_ids_get_a_procedural_icon() -> void:
	var a := IconLibrary.icon("totally_new_unit", "units")
	var b := IconLibrary.icon("another_new_thing", "abilities")
	check(a is Texture2D and a.get_size() == Vector2(128, 128), "fallback is a 128 px texture")
	check(b != null and b != a, "fallbacks are per id")
	check(IconLibrary.fallback_svg("x_1") == IconLibrary.fallback_svg("x_1"), "fallback is deterministic")
	check(IconLibrary.fallback_svg("x_1") != IconLibrary.fallback_svg("x_2"), "fallback differs per id")
	check(IconLibrary.icon_sized("totally_new_unit", "units", "disabled", 40).get_size() == Vector2(40, 40),
		"fallback states and sizes")
	check(not IconLibrary.has_icon("totally_new_unit"), "unknown id is not reported as generated")


func test_textures_are_cached_and_states_differ() -> void:
	var n := IconLibrary.icon("ant_soldier")
	check(IconLibrary.icon("ant_soldier") == n, "same id/state/size -> same texture")
	var img_n := n.get_image()
	var img_d := IconLibrary.icon("ant_soldier", "", "disabled").get_image()
	var c_n := img_n.get_pixel(64, 64)
	var c_d := img_d.get_pixel(64, 64)
	check(c_d.s < c_n.s or c_n.s < 0.05, "disabled is desaturated (%s vs %s)" % [c_d, c_n])
	var h := IconLibrary.icon("food", "", "hover").get_image().get_pixel(64, 64)
	var f := IconLibrary.icon("food").get_image().get_pixel(64, 64)
	check(h.get_luminance() >= f.get_luminance(), "derived hover is not darker")
