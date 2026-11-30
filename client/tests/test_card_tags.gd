## Card tags (card_tags.gd) on the real data: every building, unit, research
## line and spell gets a tag from the fixed lists, each tag has one colour,
## the role rules hold (main base BASE, altars HERO, ...), and the pill fits
## the top-right corner at the real button sizes without touching the hotkey
## badge (top-left) or the cost row (bottom).
extends "res://sim/tests/test_case.gd"

const DataLoader = preload("res://sim/data_loader.gd")
const CardTags = preload("res://scripts/ui/card_tags.gd")

const BUILDING := ["SUPL", "ECO", "MUT", "HERO", "BASE", "DEF", "UPG", "UTL"]
const UNIT := ["WORK", "MELEE", "RANGE", "CASTER", "FLY", "SIEGE", "TANK", "HERO"]
const RESEARCH := ["UPG", "ATK", "ARM", "TECH"]
const SPELL := ["ATK", "DEF", "HEAL", "BUFF", "ABIL"]

static var _cache = null


static func _data():
	if _cache == null:
		_cache = DataLoader.load_dir(DataLoader.default_data_dir())
	return _cache


func test_every_building_has_a_role_tag() -> void:
	var d = _data()
	var expect := {"ant_hive": "BASE", "ant_house": "SUPL", "ant_feeder": "ECO", "ant_chitin_forge": "MUT",
		"ant_royal_altar": "HERO", "ant_skyguard_tower": "DEF", "ant_upgrade_spire": "UPG"}
	for id: String in expect:
		check_eq(CardTags.building(d, d.buildings[id]), expect[id], id)
	for id: String in d.buildings:
		var t := CardTags.building(d, d.buildings[id])
		check(BUILDING.has(t), "%s (role %s) -> %s" % [id, d.buildings[id].role, t])
		if d.buildings[id].role == "base" or d.buildings[id].base_tier > 0:
			check_eq(t, "BASE", "%s main base stays BASE" % id)


func test_every_unit_research_and_spell_has_a_tag() -> void:
	var d = _data()
	for id: String in d.units:
		check(UNIT.has(CardTags.unit(d, id)), "unit %s -> %s" % [id, CardTags.unit(d, id)])
	check_eq(CardTags.unit(d, "ant_worker"), "WORK", "worker")
	for id: String in d.upgrades:
		check(RESEARCH.has(CardTags.research(d.upgrades[id], id)), "research %s" % id)
	check_eq(CardTags.research(d.upgrades["ant_upgrade_carapace"], "ant_upgrade_carapace"), "ARM", "carapace")
	for id: String in d.abilities:
		check(SPELL.has(CardTags.ability(d.abilities[id])), "spell %s" % id)
	for t: String in BUILDING + UNIT + RESEARCH + SPELL:
		check(CardTags.COLORS.has(t) and CardTags.NAMES.has(t), "%s has a colour and a full name" % t)
	check_eq(CardTags.for_action(d, "move", ""), "", "plain orders carry no tag")
	# Evolve page infusions / ascension keep the unit's type: its own tag.
	check_eq(CardTags.for_action(d, "mutate", "infuse_ant_chitin_forge@fire", "ant_worker"), "WORK", "infusion")
	check_eq(CardTags.for_action(d, "mutate", "ascend_super_ants@water", "ant_worker"), "WORK", "ascension")


## 67 px: a card button at 1280x720 and 1920x1080 (both lay out at 900 px
## virtual height). Card tags sit on build / train / mutate / research slots,
## whose keys are one letter (15 px badge); 22 px covers a wider key too.
## Spell slots are checked at their real size in card_tags_flow_test.gd.
func test_pill_fits_beside_the_hotkey_and_above_the_cost() -> void:
	var size := Vector2(67, 67)
	for key_w: float in [15.0, 22.0]:
		var hotkey := Rect2(3, 3, key_w, 15)
		for t: String in CardTags.COLORS:
			var r := CardTags.pill_rect(t, size, 3.0 + key_w)
			check(Rect2(Vector2.ZERO, size).encloses(r), "%s inside the icon (%s)" % [t, r])
			check(not r.intersects(hotkey), "%s clear of a %d px hotkey (%s)" % [t, key_w, r])
			check(r.end.y < size.y - 31.0, "%s above the cost row" % t)
