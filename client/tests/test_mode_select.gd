## Start screen logic (pure functions): the mode list, customization and its
## reset, launch flags, side and map filters, the saved choice, and the mods
## screen's enable / reorder rules.
extends "res://sim/tests/test_case.gd"

const ModeSelect = preload("res://scripts/ui/mode_select.gd")
const ModsScreen = preload("res://scripts/ui/mods_screen.gd")
const Rules = preload("res://sim/rules.gd")

const PATH := "user://test_mode_select.cfg"
const MODES := [
	{"id": "classic", "name": "Classic", "order": 10, "rules": {"fog": "normal", "raids": {"pressure": "low"}}},
	{"id": "combat_sim", "name": "Combat Sim", "order": 0,
		"rules": {"raids": {"pressure": "high"}, "game_speed": "faster", "win_conditions": [{"kind": "destroy_all_buildings"}]}},
	{"id": "arena", "name": "Arena", "order": 10, "rules": {"factions": {"allowed": ["ants"]}, "maps": {"max_players": 2}}},
]


func test_mode_list_order_and_default() -> void:
	var r := ModeSelect.mode_list(MODES, "")
	check_eq((r["list"] as Array).map(func(m: Dictionary) -> String: return m["id"]),
		["combat_sim", "arena", "classic"], "order, then id")
	check_eq(r["selected"], "combat_sim", "Combat Sim by default")
	check_eq(ModeSelect.mode_list(MODES, "classic")["selected"], "classic", "last choice remembered")
	check_eq(ModeSelect.mode_list(MODES, "gone")["selected"], "combat_sim", "stale choice falls back")
	check_eq(ModeSelect.mode_list([], "")["selected"], "", "no modes")


func test_customize_and_reset() -> void:
	var m: Dictionary = MODES[1]
	var c := ModeSelect.customize(m, {}, "fog", "off")
	check_eq(c, {"fog": "off"}, "one override")
	c = ModeSelect.customize(m, c, "raids/pressure", "brutal")
	check_eq(c, {"fog": "off", "raids": {"pressure": "brutal"}}, "nested override")
	check_eq(ModeSelect.field_value(m, c, "raids/pressure"), "brutal", "effective value")
	c = ModeSelect.customize(m, c, "raids/pressure", "high")
	check_eq(c, {"fog": "off"}, "back to the mode value drops the override")
	check_eq(ModeSelect.customize(m, {}, "supply_cap", 100), {}, "mode default = no override (int vs float)")
	check(ModeSelect.card_text(m, c)["customized"], "card marks customization")
	check(not ModeSelect.card_text(m, {})["customized"], "reset = not customized")


func test_match_flags() -> void:
	var m: Dictionary = MODES[1]
	check_eq(ModeSelect.match_flags(m, {}), PackedStringArray(["--mode=combat_sim", "--speed=faster"]), "plain")
	var f := ModeSelect.match_flags(m, {"game_speed": "slow"})
	check(Array(f).has("--speed=slow"), "customized speed: %s" % [f])
	check(Array(f).any(func(a: String) -> bool: return a.begins_with("--rules={")), "customization as JSON")


func test_filters() -> void:
	var rules = Rules.from_mode(MODES[2])
	var sides := [{"value": "red_ants", "faction": "ants", "species": true},
		{"value": "spiders", "faction": "spiders", "species": false}]
	check_eq(ModeSelect.filter_sides(sides, rules).map(func(s: Dictionary) -> String: return s["value"]),
		["red_ants"], "allowed factions")
	var maps := [{"id": "a", "players": 2}, {"id": "b", "players": 4}]
	check_eq(ModeSelect.filter_maps(maps, rules).size(), 1, "player count filter")


func test_choice_round_trips() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	check_eq(ModeSelect.load_choice(PATH)["last"], "combat_sim", "default")
	check_eq(ModeSelect.save_choice("classic", {"classic": {"fog": "off"}}, PATH), OK, "saved")
	var c := ModeSelect.load_choice(PATH)
	check_eq(c["last"], "classic", "last")
	check_eq(c["overrides"], {"classic": {"fog": "off"}}, "overrides")
	check_eq(ModsScreen.save_enabled(["x", "y"] as Array[String], PATH), OK, "mods saved")
	check_eq(ModsScreen.load_enabled(PATH), ["x", "y"] as Array[String], "mods read back")
	check_eq(ModeSelect.load_choice(PATH)["last"], "classic", "other sections kept")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


func test_mods_screen_order_rules() -> void:
	var mods := {"base": {"load_order": 0}, "a": {"load_order": 50}, "b": {"load_order": 100}, "c": {"load_order": 10}}
	var on: Array[String] = []
	on = ModsScreen.toggle(on, mods, "b", true)
	on = ModsScreen.toggle(on, mods, "a", true)
	check_eq(on, ["a", "b"] as Array[String], "inserted by load_order")
	check_eq(ModsScreen.toggle(on, mods, "base", true), on, "base is never in the list")
	check_eq(ModsScreen.move(on, "b", -1), ["b", "a"] as Array[String], "move up")
	check_eq(ModsScreen.move(on, "b", 5), on, "clamped")
	check_eq(ModsScreen.toggle(on, mods, "a", false), ["b"] as Array[String], "disable")
	check_eq(ModsScreen.rows(mods, ["b"] as Array[String]), ["base", "b", "c", "a"] as Array[String],
		"base, enabled, then the rest by load_order")
