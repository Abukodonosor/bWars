## Building purpose (building_purpose.gd) on the real data, and the guide
## in docs/BUILDINGS.md that tools/building_guide.py writes: every building
## says what it does (derived or its data "purpose"), and the doc's tag and
## sentence for every building match the game's exactly (one rule set in two
## languages: this test is what keeps them equal).
extends "res://sim/tests/test_case.gd"

const DataLoader = preload("res://sim/data_loader.gd")
const Purpose = preload("res://scripts/ui/building_purpose.gd")
const CardTags = preload("res://scripts/ui/card_tags.gd")
const World = preload("res://sim/world.gd")
const CommandCard = preload("res://scripts/ui/command_card.gd")
const BuildMenu = preload("res://scripts/ui/build_menu.gd")
const Details = preload("res://scripts/ui/selection_details.gd")

const BEGIN := "<!-- building_guide:begin"
const END := "<!-- building_guide:end -->"

static var _cache = null


static func _data():
	if _cache == null:
		_cache = DataLoader.load_dir(DataLoader.default_data_dir())
	return _cache


func test_every_building_says_what_it_does() -> void:
	var d = _data()
	for id: String in d.buildings:
		var b = d.buildings[id]
		check(not Purpose.clauses(d, b).is_empty(), "%s says what it does" % id)
		var s := Purpose.sentence(d, b)
		check(s.ends_with(".") and s[0] == s[0].to_upper() and not s.contains("  "), "%s: '%s'" % [id, s])
	check_eq(Purpose.sentence(d, d.buildings["ant_beetle_pen"]),
		"Mutates Worker Ant into Bombardier Beetle or Rhino Beetle.", "mutations from one input read 'or'")
	check(Purpose.sentence(d, d.buildings["parasite_engorgement_sac"]).contains("2 Armoured Tick + "),
		"a fusion names its inputs")
	check(Purpose.sentence(d, d.buildings["ant_chitin_forge"]).contains("; unlocks "), "unlocks what requires it")


func test_doc_guide_matches_the_game() -> void:
	var d = _data()
	var path := ProjectSettings.globalize_path("res://").path_join("../docs/BUILDINGS.md").simplify_path()
	var text := FileAccess.get_file_as_string(path)
	check(text.contains(BEGIN) and text.contains(END), "docs/BUILDINGS.md has the guide section")
	var guide := text.substr(text.find(BEGIN), text.find(END) - text.find(BEGIN))
	var seen := {}
	for line in guide.split("\n"):
		var cells := line.split("|")
		if cells.size() < 7 or not cells[2].strip_edges().begins_with("`"):
			continue
		var id := cells[2].strip_edges().trim_prefix("`").trim_suffix("`")
		check(d.buildings.has(id), "doc row %s is a building" % id)
		if not d.buildings.has(id):
			continue
		seen[id] = true
		var b = d.buildings[id]
		check_eq(cells[3].strip_edges(), CardTags.building(d, b), "%s tag in the doc" % id)
		check_eq(cells[4].strip_edges(), Purpose.sentence(d, b), "%s sentence in the doc" % id)
	for id: String in d.buildings:
		check(seen.has(id), "%s is in the guide (run python3 tools/building_guide.py)" % id)


## The same sentence in the build tooltip and the selection panel.
func test_tooltip_and_selection_panel_show_it() -> void:
	var d = _data()
	var w := World.new(d, 1, 2)
	var card := CommandCard.new()
	card._ready()
	card.world = w
	var b = d.buildings["ant_chitin_forge"]
	var want := Purpose.sentence(d, b)
	var tip: Dictionary = BuildMenu.tip(card, b, "")
	check((tip["lines"] as Array).has(want), "build tooltip has the sentence")
	var details := Details.new()
	details._ready()
	details.world = w
	var e = w.spawn_building("ant_chitin_forge", 0, Vector2i(0, 0))
	details.show_building(e)
	check(details._stats.text.begins_with(want), "selection panel shows it (%s)" % details._stats.text)
	var sac = w.spawn_building("parasite_engorgement_sac", 0, Vector2i(20000, 0))
	details.show_building(sac)
	check(details._status.text.contains("→"), "a fusion building's idle line names its inputs (%s)" % details._status.text)
	details.free()
	card.free()
