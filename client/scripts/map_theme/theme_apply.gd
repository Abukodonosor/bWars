## Applies a map's theme at match start (game.gd calls apply() once the map,
## sky cycle and fog are set up). Meadow only resets the terrain pattern;
## other open-air themes tint light, haze and wind (theme_outdoor.gd).
##
## Underground themes: the sun is switched off and the day/night cycle stops
## driving the light (sky_cycle.locked); the Fill light becomes a soft
## shadowless light from above; the sky gives way to a flat clear colour,
## ambient light and depth haze; a few point lights mark the bases, the
## centre and the crystal side caves; dust or spores fall near the camera.
## Cost: no shadow-casting light is added (the sun's shadow map goes away);
## Low keeps players + 1 point lights, no particles, no bloom.
extends RefCounted

const Themes = preload("themes.gd")
const ThemeFx = preload("theme_fx.gd")
const ThemeOutdoor = preload("theme_outdoor.gd")
const GroundSplat = preload("res://editor/map/ground_splat.gd")
const RenderSettings = preload("res://scripts/render_settings.gd")


## `game` is the game root (holds Sun, Fill, WorldEnvironment, camera_rig,
## terrain, sky_cycle, fog). Returns the theme data used.
static func apply(game: Node, map) -> Dictionary:
	var th := Themes.get_theme(str(map.theme))
	var terrain: Object = game.get("terrain")
	if terrain != null and terrain.has_method("set_theme_pattern"):
		terrain.call("set_theme_pattern", int(th["pattern"]), th["pattern_tint"], float(th["wet"]))
	if terrain != null and terrain.has_method("set_ground_detail"):
		terrain.call("set_ground_detail", GroundSplat.detail_for(RenderSettings.current_level))
	var low := RenderSettings.current_level == "low"
	if terrain != null and terrain.has_method("set_theme_gain"):
		terrain.call("set_theme_gain", float(th["floor_gain"]), float(th["wall_gain"]))
	if not bool(th["underground"]):
		ThemeOutdoor.apply(game, th, low)
		return th
	var sky: Object = game.get("sky_cycle")
	if sky != null:
		sky.set("locked", true)
	var sun := game.get_node_or_null("Sun") as DirectionalLight3D
	if sun != null:
		sun.visible = false
	var fill := game.get_node_or_null("Fill") as DirectionalLight3D
	if fill != null:
		fill.rotation_degrees = Vector3(-78, 20, 0)
		fill.light_color = th["top_light"]
		fill.light_energy = th["top_energy"]
		fill.shadow_enabled = false
	var we := game.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we != null and we.environment != null:
		_environment(we.environment, th, low)
	RenderingServer.global_shader_parameter_set("night_glow", float(th["night_glow"]))
	var fog: Object = game.get("fog")
	if fog != null and fog.has_method("set_tint"):
		fog.call("set_tint", th["fog_explored"])
	ThemeFx.add_lights(game, map, th, low)
	var rig := game.get("camera_rig") as Node3D
	if not low and rig != null:
		ThemeFx.add_particles(rig, th)
	return th


static func _environment(env: Environment, th: Dictionary, low: bool) -> void:
	env.background_mode = Environment.BG_COLOR
	env.background_color = th["background"]
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = th["ambient"]
	env.ambient_light_energy = th["ambient_energy"]
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.fog_enabled = true
	env.fog_light_color = th["fog"]
	env.fog_light_energy = 1.0
	env.fog_density = th["fog_density"]
	env.fog_sky_affect = 0.0
	env.tonemap_exposure = th["exposure"]
	env.glow_enabled = bool(th["glow"]) and not low
	if env.glow_enabled:
		env.glow_intensity = 0.6
		env.glow_hdr_threshold = 1.1


## Safety net: a theme darker than MIN_SHARE_OF_DAY gets the missing
## brightness as extra ambient light (ambient adds energy * luminance * exposure).
static func _bright_enough(th: Dictionary) -> Dictionary:
	var share := Themes.share_of_day(th)
	if share >= Themes.MIN_SHARE_OF_DAY:
		return th
	var day := Themes.DayNightCurve.brightness(Themes.DayNightCurve.KEYS["day"])
	var per_energy: float = maxf((th["ambient"] as Color).get_luminance() * float(th["exposure"]), 0.05)
	var out := th.duplicate()
	out["ambient_energy"] = float(th["ambient_energy"]) + (Themes.MIN_SHARE_OF_DAY - share) * day / per_energy
	push_warning("map theme '%s' is too dark (%.0f%% of day): ambient raised" % [th["id"], share * 100.0])
	return out
