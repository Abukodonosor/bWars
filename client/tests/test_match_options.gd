## Match setup logic (no Controls): Classic defaults, options -> rules
## overrides and back, presets, flags, filters and the saved choice.
extends "res://sim/tests/test_case.gd"

const MatchOptions = preload("res://scripts/ui/match_options.gd")
const Choices = preload("res://scripts/ui/menu_choices.gd")
const Rules = preload("res://sim/rules.gd")

const PATH := "user://test_match_options.cfg"


func _modes() -> Array:
	return Choices.load_all()["modes"]


func _classic() -> Dictionary:
	return MatchOptions.find_mode(_modes(), "classic")


## Classic = the game before modes: nothing new is forced on.
func test_classic_is_the_original_game() -> void:
	var m := _classic()
	var d := MatchOptions.defaults(m)
	check_eq(d["fog"], "off", "no fog")
	check_eq(d["raids"], "off", "no raids")
	check(not d["day_night"] and not d["xp_gating"] and not d["loot"], "no clock, gating or loot: %s" % [d])
	check(d["heroes"] and d["creeps"], "heroes and map creeps as before")
	check_eq(d["win"], "destroy_all_buildings", "win")
	var r = Rules.from_mode(m)
	check(r.start_resources.is_empty() and r.start_workers == -1, "faction start economy")
	check_eq(r.supply_cap, 100, "supply cap")
	check_eq(r.max_heroes, 0, "faction hero limit")
	var f := Array(MatchOptions.flags(m, d))
	check(not f.any(func(a: String) -> bool: return a.begins_with("--speed=")), "saved speed, no forced pace: %s" % [f])


func test_options_to_rules() -> void:
	var m := _classic()
	check(MatchOptions.to_overrides(m, MatchOptions.defaults(m)).is_empty(), "defaults = no overrides")
	var v := MatchOptions.defaults(m)
	v["raids"] = "off"
	v["creeps"] = false
	v["heroes"] = false
	v["resources"] = 200
	v["win"] = "survive"
	v["survive_minutes"] = 20
	var r = Rules.from_mode(m, MatchOptions.to_overrides(m, v))
	check_eq(r.pressure, "off", "raids off")
	check_eq(r.neutral_density_pct, 0, "creeps off")
	check(not r.heroes_allowed, "heroes off")
	check_eq(int(r.start_resources.get("food", 0)), 400, "200% of the faction start")
	check(r.has_win("survive") and int(r.win("survive")["minutes"]) == 20, "survive 20")
	v["raids"] = MatchOptions.defaults(m)["raids"]
	check(not MatchOptions.to_overrides(m, v).has("raids"), "back to default drops it")


func test_flags_without_changes() -> void:
	var f := MatchOptions.flags(_classic(), MatchOptions.defaults(_classic()))
	check(not Array(f).any(func(a: String) -> bool: return a.begins_with("--rules=")), "no overrides flag: %s" % [f])


func test_saved_choice() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	check_eq(MatchOptions.load_saved(PATH)["mode"], "classic", "default")
	check_eq(MatchOptions.save("combat_sim", {"fog": "off"}, PATH), OK, "saved")
	check_eq(MatchOptions.load_saved(PATH), {"mode": "combat_sim", "values": {"fog": "off"}}, "read back")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


func test_side_helpers() -> void:
	var species := [{"id": "red_ants", "faction": "ants"}, {"id": "orb", "faction": "spiders"}]
	check_eq(Choices.species_of(species, "ants").size(), 1, "species of a faction")
	check_eq(Choices.side_value("ants", "red_ants"), "red_ants", "species pick")
	check_eq(Choices.side_value("ants", ""), "ants", "base faction")
