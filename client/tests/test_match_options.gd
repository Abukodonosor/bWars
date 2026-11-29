## Match setup logic (no Controls): option values -> launch flags over
## Classic, the saved values, and the menu's side helpers.
extends "res://sim/tests/test_case.gd"

const MatchOptions = preload("res://scripts/ui/match_options.gd")
const Choices = preload("res://scripts/ui/menu_choices.gd")
const Rules = preload("res://sim/rules.gd")

const PATH := "user://test_match_options.cfg"


func test_defaults_are_classic() -> void:
	var d := MatchOptions.defaults()
	check(not d.has("fog"), "fog is not a match option (always on)")
	check_eq(d["raids"], "off", "no raids")
	check(not d["day_night"] and not d["loot"], "no clock, no loot")
	check(d["heroes"], "heroes")
	check_eq(d["speed"], "", "saved speed")
	check(MatchOptions.to_rules(d).is_empty(), "defaults = no overrides")
	check_eq(MatchOptions.flags(d), PackedStringArray(["--fog=normal"]), "PLAY flags: fog always on")


func test_options_to_flags() -> void:
	var v := MatchOptions.defaults()
	v["raids"] = "low"
	v["resources"] = 200
	v["speed"] = "fast"
	var patch := MatchOptions.to_rules(v)
	check_eq(patch, {"raids": "low", "start_resources_percent": 200, "game_speed": "fast"}, "patch")
	var f := Array(MatchOptions.flags(v))
	check(f.has("--speed=fast"), "speed flag: %s" % [f])
	var json: String = f.filter(func(a: String) -> bool: return a.begins_with("--rules="))[0].trim_prefix("--rules=")
	var r = Rules.from_flag(json)
	check_eq(r.pressure, "low", "round trip raids")
	check_eq(r.start_resources_pct, 200, "round trip resources")


func test_saved_values() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	check(MatchOptions.load_saved(PATH).is_empty(), "nothing saved")
	var v := MatchOptions.defaults()
	v["raids"] = "low"
	check_eq(MatchOptions.save(v, PATH), OK, "saved")
	check_eq(MatchOptions.load_saved(PATH), {"raids": "low"}, "only changes are kept")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


func test_side_helpers() -> void:
	var species := [{"id": "red_ants", "faction": "ants"}, {"id": "orb", "faction": "spiders"}]
	check_eq(Choices.species_of(species, "ants").size(), 1, "species of a faction")
	check_eq(Choices.side_value("ants", "red_ants"), "red_ants", "species pick")
	check_eq(Choices.side_value("ants", ""), "ants", "base faction")
	var all := Choices.load_all()
	check(all["maps"].any(func(m: Dictionary) -> bool: return m["id"] == "twin_hollows"), "maps listed")
	check(all["species"].any(func(s: Dictionary) -> bool: return s["id"] == "red_ants"), "species listed")
