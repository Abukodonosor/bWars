## Player settings stored in user://settings.cfg (ConfigFile). Only the game
## speed lives here for now; keep each value tolerant of a missing or
## hand-edited file.
extends RefCounted

const GameSpeed = preload("res://sim/game_speed.gd")

const PATH := "user://settings.cfg"
const SECTION := "game"


static func load_speed(path: String = PATH) -> int:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return GameSpeed.DEFAULT
	return GameSpeed.from_name(str(cfg.get_value(SECTION, "speed", GameSpeed.name_of(GameSpeed.DEFAULT))))


## Keeps every other value already in the file.
static func save_speed(speed: int, path: String = PATH) -> Error:
	var cfg := ConfigFile.new()
	cfg.load(path)
	cfg.set_value(SECTION, "speed", GameSpeed.name_of(speed))
	return cfg.save(path)
