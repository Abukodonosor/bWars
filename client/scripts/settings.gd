## Player settings, persisted to user://settings.cfg (ConfigFile). Values
## are clamped on load and save, so a hand-edited or stale file can never
## put the camera into a broken state. The game speed lives in [game], read
## and written by the static helpers at the bottom.
extends RefCounted

const GameSpeed = preload("res://sim/game_speed.gd")
const GAME_SECTION := "game"

const DEFAULT_PATH := "user://settings.cfg"
const SECTION := "camera"

const SPEED_MIN := 0.25
const SPEED_MAX := 3.0
const MARGIN_MIN := 4
const MARGIN_MAX := 40

## Tests point this somewhere else so they never touch the player's file.
static var path := DEFAULT_PATH

var edge_scroll := true
## Multiplier on the camera's base pan speed for edge scrolling.
var edge_speed := 1.0
## Edge zone width in (viewport) pixels.
var edge_margin := 16
## Keep the pointer inside the window during a match (MOUSE_MODE_CONFINED),
## so fullscreen and windowed edges behave the same.
var confine_mouse := true


static func load_settings() -> RefCounted:
	var s = new()
	var cfg := ConfigFile.new()
	if cfg.load(path) == OK:
		s.edge_scroll = bool(cfg.get_value(SECTION, "edge_scroll", s.edge_scroll))
		s.edge_speed = float(cfg.get_value(SECTION, "edge_speed", s.edge_speed))
		s.edge_margin = int(cfg.get_value(SECTION, "edge_margin", s.edge_margin))
		s.confine_mouse = bool(cfg.get_value(SECTION, "confine_mouse", s.confine_mouse))
	s.clamp_values()
	return s


func clamp_values() -> void:
	edge_speed = clampf(edge_speed, SPEED_MIN, SPEED_MAX) if is_finite(edge_speed) else 1.0
	edge_margin = clampi(edge_margin, MARGIN_MIN, MARGIN_MAX)


## Rewrites only the [camera] section: other sections (e.g. [graphics],
## owned by render_settings.gd) are loaded first and kept.
func save() -> Error:
	clamp_values()
	var cfg := ConfigFile.new()
	cfg.load(path)
	cfg.set_value(SECTION, "edge_scroll", edge_scroll)
	cfg.set_value(SECTION, "edge_speed", edge_speed)
	cfg.set_value(SECTION, "edge_margin", edge_margin)
	cfg.set_value(SECTION, "confine_mouse", confine_mouse)
	return cfg.save(path)


## Game speed from [game] speed; unknown or missing -> GameSpeed.DEFAULT.
static func load_speed(file: String = "") -> int:
	var cfg := ConfigFile.new()
	if cfg.load(file if not file.is_empty() else path) != OK:
		return GameSpeed.DEFAULT
	return GameSpeed.from_name(str(cfg.get_value(GAME_SECTION, "speed", GameSpeed.name_of(GameSpeed.DEFAULT))))


## Rewrites only [game] speed; every other section is kept.
static func save_speed(speed: int, file: String = "") -> Error:
	var f := file if not file.is_empty() else path
	var cfg := ConfigFile.new()
	cfg.load(f)
	cfg.set_value(GAME_SECTION, "speed", GameSpeed.name_of(speed))
	return cfg.save(f)
