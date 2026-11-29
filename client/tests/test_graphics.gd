## Render scaling logic, headless: preset table, Auto quality steps, unit
## LOD thresholds, settings persistence, overlay text, rig LOD and statues.
## Real frame rates need a window: check them with the F10 overlay.
extends "res://sim/tests/test_case.gd"

const Settings = preload("res://scripts/render_settings.gd")
const Graphics = preload("res://scripts/graphics_quality.gd")
const Overlay = preload("res://scripts/perf_overlay.gd")
const Registry = preload("res://scripts/models/model_registry.gd")

const ORDERED_UP := ["shadow_atlas", "shadow_splits", "render_scale", "lod_full", "lod_half", "max_animated",
	"unit_shadows", "particles"]
const ORDERED_DOWN := ["mesh_lod"]


func test_every_preset_has_every_key() -> void:
	var keys: Array = Settings.PRESETS["high"].keys()
	for level in Settings.LEVELS:
		check(Settings.PRESETS.has(level), "preset %s exists" % level)
		for k in keys:
			check(Settings.PRESETS[level].has(k), "%s has %s" % [level, k])
		check_eq(Settings.PRESETS[level].size(), keys.size(), "%s has no extra keys" % level)


func test_presets_scale_monotonically() -> void:
	for i in Settings.LEVELS.size() - 1:
		var lo: Dictionary = Settings.PRESETS[Settings.LEVELS[i]]
		var hi: Dictionary = Settings.PRESETS[Settings.LEVELS[i + 1]]
		for k in ORDERED_UP:
			check(float(hi[k]) >= float(lo[k]), "%s grows from %s to %s" % [k, Settings.LEVELS[i], Settings.LEVELS[i + 1]])
		for k in ORDERED_DOWN:
			check(float(hi[k]) <= float(lo[k]), "%s shrinks toward ultra" % k)
		check(float(lo.lod_full) <= float(lo.lod_half), "%s full-rate band inside the half-rate band" % Settings.LEVELS[i])


func test_low_preset_fits_an_integrated_gpu() -> void:
	var p: Dictionary = Settings.PRESETS["low"]
	check(not p.ssao and not p.ssil, "no screen-space AO/GI on low")
	check(p.render_scale >= 0.5 and p.render_scale < 1.0 and p.fsr, "low renders below native with FSR")
	check_eq(p.msaa, Viewport.MSAA_DISABLED, "no MSAA on low")
	check(p.shadow_atlas <= 2048 and p.shadow_splits == 2, "small shadow atlas, 2 cascades")
	check(not p.building_lights and not p.far_shadows, "no building lights or far unit shadows")
	for level in Settings.LEVELS:
		var s: float = Settings.PRESETS[level].render_scale
		check(s >= 0.5 and s <= 1.0, "%s render scale within 50-100%%" % level)


func test_adapter_guess() -> void:
	check_eq(Settings.adapter_guess("Intel", "Intel(R) UHD Graphics 620", RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU), "low", "Intel UHD")
	check_eq(Settings.adapter_guess("NVIDIA", "NVIDIA GeForce RTX 2060", RenderingDevice.DEVICE_TYPE_DISCRETE_GPU), "high", "RTX 2060")
	check_eq(Settings.adapter_guess("Mesa", "llvmpipe (LLVM 17)", RenderingDevice.DEVICE_TYPE_CPU), "low", "software")
	check_eq(Settings.adapter_guess("AMD", "Radeon", RenderingDevice.DEVICE_TYPE_OTHER), "med", "unknown")


func test_auto_steps_by_measured_frame_time() -> void:
	check_eq(Settings.auto_step("high", _frames(33.0, 180)), "med", "30 fps steps down")
	check_eq(Settings.auto_step("med", _frames(8.0, 180)), "high", "125 fps steps up")
	check_eq(Settings.auto_step("high", _frames(14.0, 180)), "high", "~70 fps stays (hysteresis)")
	check_eq(Settings.auto_step("low", _frames(40.0, 180)), "low", "never below low")
	check_eq(Settings.auto_step("ultra", _frames(5.0, 180)), "ultra", "never above ultra")
	check_eq(Settings.auto_step("high", _frames(33.0, 10)), "high", "too few samples: no change")
	# A few hitches do not drag a smooth 100 fps machine down.
	var mostly_fast := _frames(9.0, 180)
	for i in 8:
		mostly_fast[i * 20] = 80.0
	check_eq(Settings.auto_step("med", mostly_fast), "high", "p90 ignores isolated hitches")


func test_unit_lod_thresholds() -> void:
	var p: Dictionary = Settings.PRESETS["med"]
	check_eq(Settings.lod_for(5.0, 0, false, p), Settings.Lod.HIDDEN, "off-screen is hidden")
	check_eq(Settings.lod_for(p.lod_full - 1.0, 0, true, p), Settings.Lod.FULL, "near: full")
	check_eq(Settings.lod_for(p.lod_full + 1.0, 0, true, p), Settings.Lod.HALF, "mid: half rate")
	check_eq(Settings.lod_for(p.lod_half + 1.0, 0, true, p), Settings.Lod.STATUE, "far: statue")
	check_eq(Settings.lod_for(1.0, int(p.max_animated), true, p), Settings.Lod.STATUE, "over the animated budget: statue")
	check(Settings.casts_shadow(1.0, Settings.Lod.FULL, p), "near units cast shadows")
	check(not Settings.casts_shadow(p.unit_shadows + 1.0, Settings.Lod.HALF, p), "shadows capped by distance")
	check(not Settings.casts_shadow(1.0, Settings.Lod.STATUE, p), "no far statue shadows on med")


func test_particle_budget() -> void:
	Settings.use("low")
	check_eq(Settings.particles(10), 4, "low keeps 40%")
	check_eq(Settings.particles(1), 1, "never zero")
	Settings.use("high")
	check_eq(Settings.particles(10), 10, "high keeps all")


func test_settings_round_trip() -> void:
	var path := "user://test_settings_%d.cfg" % Time.get_ticks_usec()
	check_eq(Settings.load_settings(path).quality, "auto", "defaults to auto")
	check_eq(Settings.save_settings({"quality": "low", "overlay": true, "auto_level": "med"}, path), OK, "saves")
	var s := Settings.load_settings(path)
	check_eq(s.quality, "low", "quality persists")
	check_eq(s.overlay, true, "overlay persists")
	check_eq(s.auto_level, "med", "auto level persists")
	# Other sections in the shared settings file survive a save.
	var cfg := ConfigFile.new()
	cfg.load(path)
	cfg.set_value("audio", "volume", 0.5)
	cfg.save(path)
	Settings.save_settings({"quality": "ultra"}, path)
	cfg = ConfigFile.new()
	cfg.load(path)
	check_eq(cfg.get_value("audio", "volume", 0.0), 0.5, "other sections kept")
	cfg.set_value("graphics", "quality", "bogus")
	cfg.save(path)
	check_eq(Settings.load_settings(path).quality, "auto", "invalid value falls back to auto")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func test_overlay_text() -> void:
	var t := Overlay.format({"fps": 59.6, "frame_ms": 16.8, "sim_ms": 3.25, "draw_calls": 812, "primitives": 1234567,
		"units": 120, "animated": 40, "statues": 80, "quality": "auto: med"})
	for part in ["59 FPS", "16.8 ms frame", "3.2 ms sim", "812 draw calls", "1234k tris", "120 units",
			"40 animated", "80 far", "auto: med", "F10"]:
		check(t.contains(part), "overlay shows '%s' in:\n%s" % [part, t])


func test_cascade_splits_cover_the_ground_band() -> void:
	var s := Graphics.cascade_splits(Vector2(26.0, 46.0), true)
	check(s.x > 0.0 and s.x < s.y and s.y < s.z and s.z < 1.0, "splits ordered within (0,1): %s" % s)
	check(absf(s.w - 50.0) < 0.01, "max distance covers the far edge plus caster height (%.2f)" % s.w)
	check(s.x * s.w > 26.0 - Graphics.CASTER_HEIGHT, "first cascade ends past the nearest ground")


func test_rig_lod_switches_processing() -> void:
	var rig := Registry.build("ant_worker", Color.RED)
	var mesh: MeshInstance3D = rig.get("mesh")
	rig.call("set_lod", Settings.Lod.STATUE)
	check(not rig.is_processing() and not mesh.visible, "statue: no processing, skinned mesh hidden")
	rig.call("set_lod", Settings.Lod.HALF)
	check(rig.is_processing() and mesh.visible, "half rate: processing again")
	rig.call("set_lod", Settings.Lod.HIDDEN)
	var t: float = rig.call("die")
	check(t > 0.0 and rig.get("lod") == Settings.Lod.FULL, "a dying statue comes back to animate its death")
	rig.free()


func test_statue_is_a_planted_static_mesh() -> void:
	var rig := Registry.build("spider_spiderling", Color.RED)
	var statue: ArrayMesh = rig.call("statue_for_team")
	check(statue != null, "statue built")
	if statue == null:
		rig.free()
		return
	var box := statue.get_aabb()
	check(box.position.y > -0.05 and box.position.y < 0.06, "feet stand on the ground (min y %.3f)" % box.position.y)
	var skinned: ArrayMesh = (rig.get("mesh") as MeshInstance3D).mesh
	check_eq(statue.get_surface_count(), skinned.get_surface_count(), "one surface per material role")
	check(statue.surface_get_material(0) != null, "team materials baked into the surfaces")
	var a := statue.surface_get_arrays(0)
	check(a[Mesh.ARRAY_BONES] == null, "statue is not skinned")
	var twin := Registry.build("spider_spiderling", Color.RED)
	check(twin.call("statue_for_team") == statue, "same type and team share one statue mesh (one MultiMesh)")
	twin.free()
	rig.free()


## The start menu must fit 900 px; the embedded options stay one row.
func test_options_panel_is_one_compact_row() -> void:
	var panel: Control = load("res://scripts/graphics_options.gd").new()
	panel.call("_ready")   # suites run before the main loop exists
	var h := panel.get_combined_minimum_size().y
	check(h > 0.0 and h <= 40.0, "options row height %.0f px" % h)
	check_eq(panel.get_child_count(), 3, "label, quality picker, overlay toggle")
	panel.free()


## Regression: the sim's facing is in 1/Fixed.ANGLE_FULL turns, not
## fixed-point radians; reading it as radians turned every unit askew.
## Facing 0 / quarter / half / three quarters must point a -Z-forward model
## at sim +x / +y / -x / -y = client +X / +Z / -X / -Z.
func test_sim_facing_points_the_model_the_right_way() -> void:
	var Views: GDScript = load("res://scripts/entity_views.gd")
	var Ent: GDScript = load("res://sim/entity.gd")
	var Fx: GDScript = load("res://sim/fixed.gd")
	var full: int = Fx.get("ANGLE_FULL")
	var expect := [Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(0, 0, -1)]
	for i in 4:
		var e = Ent.new()
		e.facing = full * i / 4
		var yaw: float = Views.call("sim_facing", e)
		var fwd := Basis(Vector3.UP, yaw) * Vector3.FORWARD
		check(fwd.distance_to(expect[i]) < 0.01, "facing %d points %s, want %s" % [e.facing, fwd, expect[i]])
	# The screenshot case: heading sim (+X, -Y) is facing 3584 (-45 deg);
	# the model must face client (+X, -Z), not 110 degrees away.
	var e2 = Ent.new()
	e2.facing = full - full / 8
	var fwd2 := Basis(Vector3.UP, Views.call("sim_facing", e2)) * Vector3.FORWARD
	check(fwd2.distance_to(Vector3(1, 0, -1).normalized()) < 0.01, "facing %d points %s, want (+X, -Z)" % [e2.facing, fwd2])
	# Movement direction in sim (x, y) -> client (x, z) the same way.
	for d in [Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1), Vector2(1, 1).normalized()]:
		var fwd := Basis(Vector3.UP, Views.call("dir_to_yaw", d)) * Vector3.FORWARD
		check(fwd.distance_to(Vector3(d.x, 0, d.y)) < 0.01, "direction %s -> forward %s" % [d, fwd])


## Catapult arcs: rise monotonically to the apex, fall monotonically after,
## the apex is exactly arc_height above the line, and the shot lands exactly
## on the target at t = 1 (when the sim's flight time is up).
func test_ballistic_arc_math() -> void:
	var B: GDScript = load("res://scripts/ballistics.gd")
	for case in [[Vector3(0, 0, 0), Vector3(9, 0, 0), 4.0], [Vector3(2, 1, -3), Vector3(-4, 0.5, 5), 4.0],
			[Vector3(0, 0, 0), Vector3(0, 0, 3.5), 2.5]]:
		var a: Vector3 = case[0]
		var b: Vector3 = case[1]
		var h: float = case[2]
		var prev_y := -INF
		var peak := -INF
		var peak_t := 0.0
		var rising := true
		var ok := true
		for k in 101:
			var t := k / 100.0
			var p: Vector3 = B.call("arc_point", a, b, h, t)
			var line_y := lerpf(a.y, b.y, t)
			var rel := p.y - line_y
			if rel > peak:
				peak = rel
				peak_t = t
			if k > 0:
				if t <= 0.5 and p.y - lerpf(a.y, b.y, t) < prev_y - 1e-6:
					ok = false
				if t > 0.5:
					rising = false
			prev_y = rel
		check(ok, "rises monotonically to the apex (%s -> %s)" % [a, b])
		# Relative height falls after the apex.
		var falling := true
		for k in range(51, 101):
			var r1 := B.call("arc_point", a, b, h, k / 100.0).y - lerpf(a.y, b.y, k / 100.0) as float
			var r0 := B.call("arc_point", a, b, h, (k - 1) / 100.0).y - lerpf(a.y, b.y, (k - 1) / 100.0) as float
			if r1 > r0 + 1e-6:
				falling = false
		check(falling, "falls monotonically after the apex")
		check(absf(peak - h) < 1e-4 and absf(peak_t - 0.5) < 0.011, "apex %.3f at t %.2f, want %.1f at 0.5" % [peak, peak_t, h])
		check((B.call("arc_point", a, b, h, 1.0) as Vector3).distance_to(b) < 1e-5, "lands exactly on the target")
		check((B.call("arc_point", a, b, h, 0.0) as Vector3).distance_to(a) < 1e-5, "leaves from the launcher")
		var tan0: Vector3 = B.call("arc_tangent", a, b, h, 0.0)
		var tan1: Vector3 = B.call("arc_tangent", a, b, h, 1.0)
		check(tan0.y > 0.0 and tan1.y < 0.0, "fired upward, lands downward")
	# Flight time matches the sim's straight-line flight at its speed.
	check(absf(float(B.call("flight_time", Vector3.ZERO, Vector3(8, 3, 6), 10.0)) - 1.0) < 1e-5, "flight time = ground distance / speed")
	check(float(B.call("arc_height", "ballistic", 4.0, 9.0, "acid_shell")) == 4.0, "data arc height wins")
	check(float(B.call("arc_height", "", 0.0, 9.0, "barb")) < 1.0, "barbs fly a shallow arc")


## Yellow ants must read against the ground: their head and legs differ in
## luminance from every land terrain colour of the shipped map by a clear
## margin (the screenshot showed yellow ants melting into sand).
func test_yellow_ants_contrast_with_the_ground() -> void:
	var Palettes: GDScript = load("res://scripts/models/faction_palettes.gd")
	var pal: Dictionary = (Palettes.get("ANTS") as Dictionary)["yellow_ants"]
	var map: Variant = JSON.parse_string(FileAccess.get_file_as_string(
			ProjectSettings.globalize_path("res://").path_join("../maps/twin_hollows.json").simplify_path()))
	var lands := 0
	for t: Dictionary in (map as Dictionary).get("terrain_types", []):
		if not (t.get("pathing", ["ground"]) as Array).has("ground"):
			continue
		lands += 1
		var g := Color(str(t.color)).get_luminance()
		for part in ["head", "leg"]:
			var l: float = (pal[part] as Color).get_luminance()
			check(absf(l - g) >= 0.15, "yellow %s (lum %.2f) too close to %s ground (lum %.2f)" % [part, l, t.id, g])
	check(lands >= 3, "map terrain types read")


static func _frames(ms: float, n: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n)
	out.fill(ms)
	return out
