## Card tags (card_tags.gd) on the real data: every building, unit, research
## line and spell gets a tag from the fixed lists, each tag has one colour,
## the role rules hold (main base BASE, altars HERO, ...), and the pill fits
## the top-right corner at the real button sizes without touching the hotkey
## badge (top-left) or the cost row (bottom).
extends "res://sim/tests/test_case.gd"

const DataLoader = preload("res://sim/data_loader.gd")
const CardTags = preload("res://scripts/ui/card_tags.gd")
const CommandButton = preload("res://scripts/ui/command_button.gd")
const AbilitySlot = preload("res://scripts/ui/ability_slot.gd")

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


## The pill sits INSIDE the icon art, in its top-right corner, at the real
## sizes: 67 px card buttons (1280x720 and 1920x1080 both lay out at 900 px
## virtual height; keys are one letter, "^A" covers the widest) and 48 px
## spell slots. Clear of the hotkey badge and above the cost row.
func test_pill_sits_inside_the_icon_top_right() -> void:
	var b := CommandButton.new()
	b.size = Vector2(67, 67)
	for key: String in ["W", "^A"]:
		b.hotkey = key
		var hk := Rect2(3, 3, b.hotkey_width(), 15)
		for t: String in CardTags.COLORS:
			b.set_meta("tag", t)
			var r: Rect2 = b.tag_rect()
			var icon: Rect2 = b.icon_rect()
			check(icon.encloses(r), "%s inside the icon art %s (%s)" % [t, icon, r])
			check(absf(r.end.x - (icon.end.x - 1.0)) < 0.5 and absf(r.position.y - (icon.position.y + 1.0)) < 0.5,
				"%s in the art's top-right corner" % t)
			check(not r.intersects(hk), "%s clear of hotkey %s (%s)" % [t, key, r])
			check(r.end.y < b.size.y - 31.0, "%s above the cost row" % t)
	b.free()
	var sl := AbilitySlot.new()
	sl.size = Vector2(48, 48)
	sl.hotkey = "Q"
	for t: String in SPELL:
		var r := CardTags.pill_rect(t, sl.icon_rect(), 18.0)
		check(sl.icon_rect().encloses(r) and not r.intersects(Rect2(3, 3, 15, 15)), "spell %s inside the art, clear of the key (%s)" % [t, r])
	sl.free()
