## Edge-scroll zone maths, camera settings persistence, and when the mouse
## is confined. Pure functions: no window, no scene tree.
extends "res://sim/tests/test_case.gd"

const RtsCamera = preload("res://scripts/rts_camera.gd")
const Settings = preload("res://scripts/settings.gd")
const Game = preload("res://scripts/game.gd")

const SIZE := Vector2(1600, 900)


func _edge(p: Vector2, margin := 16.0) -> Vector2:
	return RtsCamera.edge_vector(p, SIZE, margin, 0.5)


func test_middle_and_just_outside_the_zone_do_not_scroll() -> void:
	check_eq(_edge(SIZE / 2.0), Vector2.ZERO, "centre")
	check_eq(_edge(Vector2(16, 450)), Vector2.ZERO, "16 px from the left with a 16 px zone")
	check_eq(_edge(Vector2(SIZE.x - 1 - 16, 450)), Vector2.ZERO, "16 px from the right")


func test_each_edge_scrolls_its_way_at_full_speed_on_the_last_pixel() -> void:
	check_eq(_edge(Vector2(0, 450)), Vector2(-1, 0), "left")
	check_eq(_edge(Vector2(SIZE.x - 1, 450)), Vector2(1, 0), "right")
	check_eq(_edge(Vector2(800, 0)), Vector2(0, -1), "top")
	check_eq(_edge(Vector2(800, SIZE.y - 1)), Vector2(0, 1), "bottom (over the HUD frame)")


func test_corners_scroll_diagonally() -> void:
	check_eq(_edge(Vector2(0, 0)), Vector2(-1, -1), "top-left")
	check_eq(_edge(Vector2(SIZE.x - 1, SIZE.y - 1)), Vector2(1, 1), "bottom-right")
	check_eq(_edge(Vector2(3, SIZE.y - 3)).sign(), Vector2(-1, 1), "near bottom-left")


func test_speed_ramps_up_toward_the_edge() -> void:
	var inner := absf(_edge(Vector2(15, 450)).x)
	var mid := absf(_edge(Vector2(8, 450)).x)
	var outer := absf(_edge(Vector2(0, 450)).x)
	check(inner >= 0.5 and inner < mid and mid < outer, "0.5 at the inner border rising to 1 (%.2f, %.2f, %.2f)" % [inner, mid, outer])
	check_eq(RtsCamera.edge_vector(Vector2(15, 450), SIZE, 16, 1.0), Vector2(-1, 0), "ramp_min 1 = constant speed")


func test_zone_width_follows_the_margin() -> void:
	check_eq(_edge(Vector2(14, 450), 12.0), Vector2.ZERO, "12 px zone: 14 px in is outside")
	check(_edge(Vector2(14, 450), 20.0).x < 0.0, "20 px zone: 14 px in scrolls")


func test_outside_points_count_as_on_the_edge_and_tiny_windows_never_scroll() -> void:
	check_eq(_edge(Vector2(-40, 450)), Vector2(-1, 0), "left of the window")
	check_eq(_edge(Vector2(800, SIZE.y + 50)), Vector2(0, 1), "below the window")
	check_eq(RtsCamera.edge_vector(Vector2(0, 0), Vector2(20, 20), 16), Vector2.ZERO, "window smaller than two zones")


func test_settings_round_trip_and_clamp() -> void:
	var saved_path := Settings.path
	Settings.path = "user://test_settings_%d.cfg" % Time.get_ticks_usec()
	var fresh = Settings.load_settings()
	check(fresh.edge_scroll and is_equal_approx(fresh.edge_speed, 1.0) and fresh.edge_margin == 16 and fresh.confine_mouse,
		"no file: defaults (edge scroll on, 1x, 16 px, confined)")
	fresh.edge_scroll = false
	fresh.edge_speed = 2.0
	fresh.confine_mouse = false
	check_eq(fresh.save(), OK, "saves")
	var back = Settings.load_settings()
	check(not back.edge_scroll and is_equal_approx(back.edge_speed, 2.0) and not back.confine_mouse, "loads what was saved")
	var cfg := ConfigFile.new()
	cfg.set_value("camera", "edge_speed", 99.0)
	cfg.set_value("camera", "edge_margin", -5)
	cfg.save(Settings.path)
	var bad = Settings.load_settings()
	check(is_equal_approx(bad.edge_speed, Settings.SPEED_MAX) and bad.edge_margin == Settings.MARGIN_MIN, "out-of-range values are clamped")
	var f := FileAccess.open(Settings.path, FileAccess.WRITE)
	f.store_string("not [a config")
	f.close()
	check(Settings.load_settings().edge_scroll, "a corrupt file falls back to defaults")
	var other := ConfigFile.new()
	other.set_value("graphics", "quality", "high")
	other.save(Settings.path)
	var s = Settings.load_settings()
	s.edge_speed = 1.25
	s.save()
	var merged := ConfigFile.new()
	merged.load(Settings.path)
	check(merged.get_value("graphics", "quality", "") == "high" and is_equal_approx(float(merged.get_value("camera", "edge_speed", 0.0)), 1.25),
		"saving camera settings keeps the [graphics] section")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
	Settings.path = saved_path


func test_camera_takes_the_settings() -> void:
	var rig = RtsCamera.new()
	var s = Settings.new()
	s.edge_scroll = false
	s.edge_speed = 1.5
	s.edge_margin = 20
	rig.apply_settings(s)
	check(not rig.edge_pan_enabled and is_equal_approx(rig.edge_speed, 1.5) and rig.edge_margin_px == 20, "applied")
	rig.free()


func test_mouse_is_confined_only_while_playing() -> void:
	check_eq(Game.mouse_mode_for(true, true, false, false), Input.MOUSE_MODE_CONFINED, "playing: confined")
	check_eq(Game.mouse_mode_for(true, false, false, false), Input.MOUSE_MODE_VISIBLE, "alt-tabbed: released")
	check_eq(Game.mouse_mode_for(true, true, true, false), Input.MOUSE_MODE_VISIBLE, "end screen: released")
	check_eq(Game.mouse_mode_for(true, true, false, true), Input.MOUSE_MODE_VISIBLE, "paused: released")
	check_eq(Game.mouse_mode_for(false, true, false, false), Input.MOUSE_MODE_VISIBLE, "setting off: never confined")
