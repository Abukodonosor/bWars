## Role colours and glyph keys, the five build tabs, the beginner settings,
## the hints data and the Controls card / movement glyph tables.
extends "res://sim/tests/test_case.gd"

const DataLoader = preload("res://sim/data_loader.gd")
const BuildingRoles = preload("res://scripts/ui/building_roles.gd")
const BuildMenu = preload("res://scripts/ui/build_menu.gd")
const Settings = preload("res://scripts/ui/beginner/beginner_settings.gd")
const Hints = preload("res://scripts/ui/beginner/hints.gd")
const ControlsCard = preload("res://scripts/ui/beginner/controls_card.gd")
const MovementGlyph = preload("res://scripts/ui/beginner/movement_glyph.gd")
const GameData = preload("res://sim/game_data.gd")

const PATH := "user://test_beginner.cfg"

static var _cache = null


static func _data():
	if _cache == null:
		_cache = DataLoader.load_dir(DataLoader.default_data_dir())
	return _cache


func test_roles_of_real_buildings() -> void:
	var d = _data()
	var expect := {"ant_hive": "base", "ant_house": "supply", "ant_upgrade_spire": "tech",
		"ant_skyguard_tower": "defense", "ant_feeder": "food"}
	for id: String in expect:
		check_eq(BuildingRoles.role_of(d, d.buildings[id]), expect[id], id)
	for id: String in d.buildings:
		var r := BuildingRoles.role_of(d, d.buildings[id])
		check(BuildMenu.ROLE_TAB.has(r), "%s role '%s' has a build tab" % [id, r])
		check(BuildingRoles.COLORS.has(r), "%s role '%s' has a colour" % [id, r])


func test_build_tabs_and_next_tab() -> void:
	var d = _data()
	check_eq(BuildMenu.TABS, ["Supply", "Economy", "Army", "Tech", "Defense"], "five tabs")
	check_eq(BuildMenu.PURPOSES.size(), 5, "a purpose per tab")
	var all: Array[GameData.BuildingDef] = [d.buildings["ant_house"], d.buildings["ant_skyguard_tower"]]
	check_eq(BuildMenu.on_tab(all, 0, d).size(), 1, "house on Supply")
	check_eq(BuildMenu.next_tab(all, 0, d), 4, "next non-empty tab is Defense")
	check_eq(BuildMenu.next_tab(all, 4, d), 0, "wraps to Supply")


func test_checklist_first_match_only() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	check(Settings.checklist_on(PATH), "auto: on in the first match")
	Settings.count_match(PATH)
	check(not Settings.checklist_on(PATH), "auto: off afterwards")
	Settings.set_value("checklist", "on", PATH)
	check(Settings.checklist_on(PATH), "always on")
	check(not Settings.was_shown("tab_groups", PATH), "hint not shown yet")
	Settings.mark_shown("tab_groups", PATH)
	check(Settings.was_shown("tab_groups", PATH), "hint shown once")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


func test_hints_data_and_tables() -> void:
	var hints := Hints.load_hints(DataLoader.default_data_dir().path_join("hints.json"))
	var triggers := hints.map(func(h: Dictionary) -> String: return str(h["trigger"]))
	for t in ["supply_almost_full", "idle_workers", "base_upgrade_ready", "hero_ready", "tab_groups", "follow"]:
		check(triggers.has(t), "hint for %s" % t)
	check_eq(ControlsCard.KEYS.map(func(k: Array) -> String: return k[0]),
		["B", "A", "S", "H", "Tab", "F", "Ctrl+1", "F8", "E", "T"], "the ten controls")
	check_eq(MovementGlyph.kind_of(_data().units["ant_alate"]), "air", "flyer: wing")
