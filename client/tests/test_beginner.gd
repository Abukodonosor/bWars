## Role colours, glyphs and purposes, the opt-in beginner settings, the
## hints data, the F12 ten-key list and the movement glyph table.
extends "res://sim/tests/test_case.gd"

const DataLoader = preload("res://sim/data_loader.gd")
const BuildingRoles = preload("res://scripts/ui/building_roles.gd")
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
		check(BuildingRoles.COLORS.has(r), "%s role '%s' has a colour" % [id, r])


func test_build_tip_carries_role_glyph_and_purpose() -> void:
	for k: String in BuildingRoles.NAMES:
		check(not str(BuildingRoles.PURPOSES.get(k, "")).is_empty(), "purpose line for %s" % k)


func test_beginner_help_is_opt_in() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	check(not Settings.checklist_on(PATH), "checklist off by default")
	check(not Settings.hints_on(PATH), "hint toasts off by default")
	Settings.set_value("checklist", true, PATH)
	check(Settings.checklist_on(PATH), "opted in")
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
