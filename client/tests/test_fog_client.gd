## Client fog of war logic without rendering: grid -> mask bytes, Low
## quality downsampling, minimap fog, settings persistence and the in-game
## toggle (FogView.toggle / button_state / shows).
extends "res://sim/tests/test_case.gd"

const FogMask = preload("res://scripts/fog/fog_mask.gd")
const FogSettings = preload("res://scripts/fog/fog_settings.gd")
const FogView = preload("res://scripts/fog/fog_view.gd")
const DataLoader = preload("res://sim/data_loader.gd")
const World = preload("res://sim/world.gd")
const Command = preload("res://sim/command.gd")
const Fixed = preload("res://sim/fixed.gd")

const PATH := "user://test_fog_settings.cfg"


static func at(x: float, y: float) -> Vector2i:
	return Vector2i(Fixed.from_float(x), Fixed.from_float(y))


static func fog_world(allow: bool) -> World:
	var data := DataLoader.load_dir(ProjectSettings.globalize_path("res://sim/tests/fixtures"))
	var w := World.new(data, 1, 2)
	w.configure_fog({"mode": "normal", "allow_reveal": allow})
	return w


func test_grid_to_mask_bytes() -> void:
	var states := PackedByteArray([FogMask.UNEXPLORED, FogMask.EXPLORED, FogMask.VISIBLE, FogMask.VISIBLE])
	var mask := FogMask.grid_to_mask(states)
	check_eq(mask, PackedByteArray([0, 128, 255, 255]), "black, grey, clear")
	check_eq(FogMask.mask_value(9), FogMask.MASK_UNEXPLORED, "unknown state reads as unexplored")


func test_low_quality_downsamples() -> void:
	# 3x2 grid, factor 2 -> 2x1: blocks [0,128 / 255,255] and [255 / 0] (edge).
	var mask := PackedByteArray([0, 128, 255, 255, 255, 0])
	var ds := FogMask.downsample(mask, 3, 2, 2)
	check_eq(ds["w"], 2, "width rounds up")
	check_eq(ds["h"], 1, "height")
	check_eq(ds["bytes"], PackedByteArray([(0 + 128 + 255 + 255) / 4, (255 + 0) / 2]), "block averages")
	check_eq(FogMask.downsample(mask, 3, 2, 1)["bytes"], mask, "factor 1 is unchanged")
	check(FogMask.quality("low")["downsample"] == 2 and not FogMask.quality("low")["animate"], "Low: smaller, still")
	check(FogMask.quality("high")["animate"], "High animates")


func test_fog_alpha_curve() -> void:
	check_eq(FogMask.fog_alpha(0), 1.0, "unexplored is opaque black")
	check(absf(FogMask.fog_alpha(128) - FogMask.EXPLORED_ALPHA) < 0.03, "explored is dim")
	check_eq(FogMask.fog_alpha(255), 0.0, "visible is clear")


func test_minimap_fog() -> void:
	var states := PackedByteArray([FogMask.UNEXPLORED, FogMask.EXPLORED, FogMask.VISIBLE])
	var rgba := FogMask.minimap_overlay(states)
	check_eq(rgba.size(), 12, "RGBA per cell")
	check_eq(rgba[3], FogMask.MINIMAP_UNEXPLORED_ALPHA, "unexplored black")
	check_eq(rgba[7], FogMask.MINIMAP_EXPLORED_ALPHA, "explored dimmed")
	check_eq(rgba[11], 0, "visible clear")
	check(FogMask.minimap_shows(FogMask.EXPLORED, true, true), "own units always")
	check(not FogMask.minimap_shows(FogMask.EXPLORED, false, true), "enemy units only when visible")
	check(FogMask.minimap_shows(FogMask.EXPLORED, false, false), "buildings and resources once explored")
	check(not FogMask.minimap_shows(FogMask.UNEXPLORED, false, false), "nothing in the black")


func test_settings_round_trip() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	var s = FogSettings.load_fog(PATH)
	# Fog of war is always on in the normal game (c6ade7c): Standard by default.
	check(s.mode == "normal" and not s.reveal and s.vision_ring, "defaults")
	var cfg := ConfigFile.new()
	cfg.set_value("camera", "edge_speed", 2.0)
	cfg.save(PATH)
	s.mode = "explored"
	s.reveal = true
	s.vision_ring = false
	check_eq(s.save(PATH), OK, "saved")
	var back = FogSettings.load_fog(PATH)
	check(back.mode == "explored" and back.reveal and not back.vision_ring, "read back")
	cfg = ConfigFile.new()
	cfg.load(PATH)
	check_eq(cfg.get_value("camera", "edge_speed", 0.0), 2.0, "other sections kept")
	cfg.set_value("fog", "mode", "x-ray")
	cfg.save(PATH)
	check_eq(FogSettings.load_fog(PATH).mode, "normal", "garbage mode falls back to the default")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


func test_toggle_reveals_instantly_and_sends_the_command() -> void:
	var w := fog_world(true)
	var enemy := w.spawn_unit("ant_soldier", 1, at(80, 80))
	w.spawn_unit("ant_soldier", 0, at(20, 20))
	w.step()
	var sent: Array = []
	var fs = FogSettings.new()
	var view := FogView.new()
	view.issue = func(c: Command) -> void:
		sent.append(c)
		w.issue(c)
	view.setup(w, 0, true, fs)
	check(not view.shows(enemy), "enemy in fog hidden")
	check(view.button_state()["on"], "eye shows fog on")
	# The settings file is the test copy, never the player's.
	var old_path: String = FogSettings.Settings.path
	FogSettings.Settings.path = PATH
	var note := view.toggle()
	check_eq(note, "Fog of war off", "notice")
	check(view.shows(enemy), "revealed at once, before the sim ticks")
	check(not view.button_state()["on"], "eye shows fog off")
	check(sent.size() == 1 and sent[0].type == Command.Type.SET_FOG and sent[0].type_id == "reveal", "command sent")
	w.step()
	check(w.reveal_map, "sim follows")
	check_eq(view.toggle(), "Fog of war on", "toggle back")
	w.step()
	check(not w.reveal_map and not view.shows(enemy), "fog back")
	check(FogSettings.load_fog(PATH).reveal == false, "choice persisted")
	FogSettings.Settings.path = old_path
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	view.free()


func test_versus_toggle_only_flips_the_vision_ring() -> void:
	var w := fog_world(false)
	var enemy := w.spawn_unit("ant_soldier", 1, at(80, 80))
	w.step()
	var fs = FogSettings.new()
	var view := FogView.new()
	var sent: Array = []
	view.issue = func(c: Command) -> void: sent.append(c)
	view.setup(w, 0, false, fs)
	var old_path: String = FogSettings.Settings.path
	FogSettings.Settings.path = PATH
	var note := view.toggle()
	check(note.begins_with("Vision range overlay off"), "versus: ring toggle (%s)" % note)
	check(sent.is_empty(), "no reveal command in versus")
	check(not view.shows(enemy), "still fogged")
	check(view.button_state()["tip"].contains("not") or view.button_state()["tip"].contains("off in this match"), "tooltip explains")
	FogSettings.Settings.path = old_path
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	view.free()


func test_fog_off_match_shows_everything() -> void:
	var data := DataLoader.load_dir(ProjectSettings.globalize_path("res://sim/tests/fixtures"))
	var w := World.new(data, 1, 2)
	w.configure_fog({"mode": "off"})
	var enemy := w.spawn_unit("ant_soldier", 1, at(80, 80))
	var view := FogView.new()
	view.setup(w, 0, true, FogSettings.new())
	check(view.shows(enemy), "no fog")
	check(view.minimap_texture() == null, "no minimap fog")
	check(not view.button_state()["enabled"], "eye disabled")
	view.free()


func test_mask_texture_follows_the_grid() -> void:
	var w := fog_world(true)
	w.spawn_unit("ant_soldier", 0, at(20, 20))
	w.step()
	var view := FogView.new()
	view.setup(w, 0, true, FogSettings.new())
	var st := view.states()
	check_eq(st.size(), w.vision.w * w.vision.h, "one state per cell")
	check_eq(st[w.vision.cell_index(at(20, 20))], FogMask.VISIBLE, "unit cell visible")
	check_eq(st[w.vision.cell_index(at(100, 100))], FogMask.UNEXPLORED, "far away black")
	check(view.minimap_texture() != null, "minimap fog texture built")
	view.free()
