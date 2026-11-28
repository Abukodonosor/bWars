## Window, render scale and audio settings in user://settings.cfg
## ([display] and [audio]; other sections are kept). Applied at start by the
## main menu and on Options > Apply. Graphics quality stays in
## render_settings.gd; a render scale above 0 overrides its preset's scale
## (graphics_quality.gd reads render_scale_override()).
extends RefCounted

const Settings = preload("res://scripts/settings.gd")

const WINDOW_MODES: Array[String] = ["borderless", "windowed", "fullscreen"]
const WINDOW_MODE_LABELS: Array[String] = ["Borderless fullscreen", "Windowed", "Fullscreen"]
## "fit" = 90% of the usable screen (taskbar excluded): the default, so the
## window never starts larger than the monitor.
const RESOLUTIONS: Array[String] = ["fit", "1280x720", "1366x768", "1600x900", "1920x1080", "2560x1440", "3840x2160"]
## Render scale choices; 0 = the quality preset decides.
const SCALES: Array[float] = [0.0, 0.5, 0.67, 0.75, 0.85, 1.0]
const BUSES: Array[String] = ["Master", "Music", "Effects"]
const DEFAULTS := {"window_mode": "borderless", "resolution": "fit", "vsync": true, "render_scale": 0.0,
	"Master": 80, "Music": 70, "Effects": 80, "tooltips": true}


static func load_all(file: String = "") -> Dictionary:
	var cfg := ConfigFile.new()
	cfg.load(file if not file.is_empty() else Settings.path)
	var out := DEFAULTS.duplicate()
	for k in ["window_mode", "resolution", "vsync", "render_scale"]:
		out[k] = cfg.get_value("display", k, DEFAULTS[k])
	for b in BUSES:
		out[b] = clampi(int(cfg.get_value("audio", b.to_lower(), DEFAULTS[b])), 0, 100)
	out["tooltips"] = bool(cfg.get_value("game", "tooltips", true))
	if not WINDOW_MODES.has(str(out["window_mode"])):
		out["window_mode"] = DEFAULTS["window_mode"]
	if not RESOLUTIONS.has(str(out["resolution"])):
		out["resolution"] = DEFAULTS["resolution"]
	out["render_scale"] = clampf(float(out["render_scale"]), 0.0, 1.0)
	return out


static func save_all(s: Dictionary, file: String = "") -> Error:
	var f := file if not file.is_empty() else Settings.path
	var cfg := ConfigFile.new()
	cfg.load(f)
	for k in ["window_mode", "resolution", "vsync", "render_scale"]:
		cfg.set_value("display", k, s.get(k, DEFAULTS[k]))
	for b in BUSES:
		cfg.set_value("audio", b.to_lower(), int(s.get(b, DEFAULTS[b])))
	cfg.set_value("game", "tooltips", bool(s.get("tooltips", true)))
	return cfg.save(f)


static func render_scale_override() -> float:
	return float(load_all()["render_scale"])


static func tooltips_enabled() -> bool:
	return bool(load_all()["tooltips"])


static func parse_resolution(r: String) -> Vector2i:
	var p := r.split("x")
	return Vector2i(p[0].to_int(), p[1].to_int()) if p.size() == 2 else Vector2i(1600, 900)


## Client size for windowed mode: the chosen resolution, never more than 90%
## of the usable screen (room for the title bar and window borders).
static func windowed_size(resolution: String, usable: Vector2i) -> Vector2i:
	var cap := Vector2i(roundi(usable.x * 0.9), roundi(usable.y * 0.9))
	if resolution == "fit":
		return cap
	var want := parse_resolution(resolution)
	return Vector2i(mini(want.x, cap.x), mini(want.y, cap.y))


## Applies window mode, size, vsync, render scale and audio volumes.
static func apply(window: Window, s: Dictionary = {}) -> void:
	if s.is_empty():
		s = load_all()
	apply_audio(s)
	# Tooltips off = an hour's hover delay (the viewport reads this setting live).
	ProjectSettings.set_setting("gui/timers/tooltip_delay_sec", 0.5 if bool(s["tooltips"]) else 3600.0)
	if window == null or DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if bool(s["vsync"]) else DisplayServer.VSYNC_DISABLED)
	match str(s["window_mode"]):
		"fullscreen":
			window.mode = Window.MODE_EXCLUSIVE_FULLSCREEN
		"borderless":
			window.mode = Window.MODE_FULLSCREEN
		_:
			window.mode = Window.MODE_WINDOWED
			var usable := DisplayServer.screen_get_usable_rect(window.current_screen)
			window.size = windowed_size(str(s["resolution"]), usable.size)
			# Centred in the usable area (not the whole screen) so the title
			# bar and the bottom stay clear of panels and the taskbar.
			window.position = usable.position + (usable.size - window.size) / 2
	if float(s["render_scale"]) > 0.0:
		window.scaling_3d_scale = float(s["render_scale"])


## Volumes 0-100 to bus dB; buses missing from the layout are created.
static func apply_audio(s: Dictionary) -> void:
	for b in BUSES:
		var i := AudioServer.get_bus_index(b)
		if i < 0:
			AudioServer.add_bus()
			i = AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, b)
			AudioServer.set_bus_send(i, "Master")
		var v := clampf(float(s.get(b, DEFAULTS[b])) / 100.0, 0.0, 1.0)
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.0001)))
		AudioServer.set_bus_mute(i, v <= 0.0)
