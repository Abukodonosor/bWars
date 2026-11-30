## Tuning UI: the model (presets, sanitising, saved overrides, the --rules
## patch), the sliders widget and the lobby / launch wiring.
extends "res://sim/tests/test_case.gd"

const TuningView = preload("res://scripts/tuning_view.gd")
const TuningSliders = preload("res://scripts/ui/tuning_sliders.gd")
const MatchOptions = preload("res://scripts/ui/match_options.gd")

const PATH := "user://test_tuning.cfg"


func test_presets_and_resolve() -> void:
	var v := TuningView.resolve("faster", {"unit_hp": 2.0})
	check_eq(v["move_speed"], 1.3, "preset value")
	check_eq(v["unit_hp"], 2.0, "override over the preset")
	check_eq(v["income"], 1.0, "untouched key at 1.0")
	check(TuningView.keys().size() >= 20, "every key listed")
	for p: String in TuningView.PRESET_NAMES:
		check(TuningView.PRESET_TIPS.has(p), "tip for %s" % p)


func test_sanitize_bounds_and_unknown_keys() -> void:
	var s := TuningView.sanitize({"unit_hp": 99.0, "bogus": 2.0, "income": "x", "healing": 0.0})
	check_eq(s["unit_hp"], TuningView.MAX, "clamped high")
	check_eq(s["healing"], TuningView.MIN, "clamped low")
	check(not s.has("bogus") and not s.has("income"), "unknown and non-numbers dropped")


func test_overrides_round_trip_only_changed_keys() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	var all := TuningView.resolve("classic", {"gather_rate": 1.5})
	check_eq(TuningView.save_overrides(all, PATH), OK, "saved")
	check_eq(TuningView.load_overrides(PATH), {"gather_rate": 1.5}, "only keys off 1.0 kept")
	check_eq(TuningView.rules_patch("classic", {}), {}, "nothing tuned: no rules fields")
	check_eq(TuningView.rules_patch("brutal", {"gather_rate": 1.5}),
		{"tuning_preset": "brutal", "tuning": {"gather_rate": 1.5}}, "preset + overrides")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


func test_sliders_presets_and_resets() -> void:
	var s := TuningSliders.new()
	s.build({"unit_hp": 1.5})
	check_eq(s.values["unit_hp"], 1.5, "start value")
	var got := []
	s.changed.connect(func(v: Dictionary) -> void: got.append(v))
	(s.find_child("PresetEpic", true, false) as Button).pressed.emit()
	check_eq(s.values["resource_amounts"], 1.5, "Epic preset fills the sliders")
	(s.find_child("Row_unit_hp", true, false).find_child("Reset", true, false) as Button).pressed.emit()
	check_eq(s.values["unit_hp"], 1.0, "per-slider reset")
	(s.find_child("ResetAll", true, false) as Button).pressed.emit()
	check(s.values.values().all(func(x: float) -> bool: return is_equal_approx(x, 1.0)), "Reset all")
	check_eq(got.size(), 3, "each edit reported")
	s.free()


func test_lobby_preset_option() -> void:
	var o := MatchOptions.option("tuning")
	check(not o.is_empty() and o[5] == "tuning_preset", "lobby option maps to Rules.tuning_preset")
	check_eq(MatchOptions.defaults()["tuning"], "classic", "classic by default")
	check_eq(MatchOptions.to_rules({"tuning": "epic"}), {"tuning_preset": "epic"}, "a pick goes to --rules")
