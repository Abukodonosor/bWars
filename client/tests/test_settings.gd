## user://settings.cfg: game speed persists and bad files fall back.
extends "res://sim/tests/test_case.gd"

const Settings = preload("res://scripts/settings.gd")
const GameSpeed = preload("res://sim/game_speed.gd")

const PATH := "user://test_settings.cfg"


func test_speed_round_trips_and_keeps_other_values() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	check_eq(Settings.load_speed(PATH), GameSpeed.DEFAULT, "no file: default (Faster)")
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "volume", 7)
	cfg.save(PATH)
	check_eq(Settings.save_speed(GameSpeed.Speed.SLOW, PATH), OK, "saved")
	check_eq(Settings.load_speed(PATH), GameSpeed.Speed.SLOW, "read back")
	cfg = ConfigFile.new()
	cfg.load(PATH)
	check_eq(cfg.get_value("audio", "volume", 0), 7, "other settings kept")
	cfg.set_value("game", "speed", "warp9")
	cfg.save(PATH)
	check_eq(Settings.load_speed(PATH), GameSpeed.DEFAULT, "garbage: default")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
