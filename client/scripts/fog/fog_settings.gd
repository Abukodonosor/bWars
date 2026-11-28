## Fog of war choices, persisted in user://settings.cfg section [fog]. Other
## sections are kept (Settings, RenderSettings and game speed share the file).
##   mode         match setting: "normal" | "explored" | "off" (start screen)
##   reveal       in-game toggle (F7 / eye button): map revealed (vs bot, sandbox)
##   vision_ring  draw the selected unit's sight circle
extends RefCounted

const Settings = preload("res://scripts/settings.gd")
const SECTION := "fog"
const MODES: Array[String] = ["normal", "explored", "off"]
const MODE_LABELS: Array[String] = ["Normal", "Explored only", "Off"]
## Free in every branch: F1-F3 heroes, F8 idle workers, F9 collision, F10 FPS, F12 help.
const TOGGLE_KEY := KEY_F7
const TOGGLE_KEY_NAME := "F7"

var mode := "normal"
var reveal := false
var vision_ring := true


static func load_fog(file: String = "") -> RefCounted:
	var s = new()
	var cfg := ConfigFile.new()
	if cfg.load(file if not file.is_empty() else Settings.path) == OK:
		s.mode = str(cfg.get_value(SECTION, "mode", s.mode))
		s.reveal = bool(cfg.get_value(SECTION, "reveal", s.reveal))
		s.vision_ring = bool(cfg.get_value(SECTION, "vision_ring", s.vision_ring))
	if not MODES.has(s.mode):
		s.mode = "normal"
	return s


## Rewrites only [fog]; every other section is kept.
func save(file: String = "") -> Error:
	if not MODES.has(mode):
		mode = "normal"
	var f := file if not file.is_empty() else Settings.path
	var cfg := ConfigFile.new()
	cfg.load(f)
	cfg.set_value(SECTION, "mode", mode)
	cfg.set_value(SECTION, "reveal", reveal)
	cfg.set_value(SECTION, "vision_ring", vision_ring)
	return cfg.save(f)
