## Building tooltip role line (card_pages.gd _role_text) on the real data:
## every building's line builds, and fusion mutations, which have no
## from_unit, name their inputs instead of failing on a missing unit key
## (regression: parasite_engorgement_sac, termite_nursery and other fusion
## buildings raised a script error in the build menu tooltip).
extends "res://sim/tests/test_case.gd"

const DataLoader = preload("res://sim/data_loader.gd")
const World = preload("res://sim/world.gd")
const CommandCard = preload("res://scripts/ui/command_card.gd")
const CardPages = preload("res://scripts/ui/card_pages.gd")


func _pages() -> CardPages:
	var card := CommandCard.new()
	card.world = World.new(DataLoader.load_dir(DataLoader.default_data_dir()), 1, 2)
	return card.pages


func test_every_building_role_line_builds() -> void:
	var p := _pages()
	for id: String in p.cc.world.data.buildings:
		var text := p._role_text(p.cc.world.data.buildings[id])
		check(not text.contains("?"), "%s role line has no unknown unit: %s" % [id, text])
	p.cc.free()


func test_fusion_names_its_inputs() -> void:
	var p := _pages()
	var text := p._role_text(p.cc.world.data.buildings["parasite_engorgement_sac"])
	check(text.contains("2× Armoured") and text.contains("→ Behemoth"), "fusion reads inputs → output: %s" % text)
	var feed := p._role_text(p.cc.world.data.buildings["termite_nursery"])
	check(feed.contains("Bloodworm") and feed.contains("Maggot"), "feeding fusion named: %s" % feed)
	p.cc.free()
