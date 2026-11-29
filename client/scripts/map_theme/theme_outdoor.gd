## Open-air map themes (desert, swamp, canyon, grove, flats): the sun and the
## day/night cycle stay in charge, the theme only tints them. Keys (all
## optional, meadow sets none so it is untouched):
##   sun_tint, sky_tint (ambient and sky), fog_tint   Color multipliers
##   haze      float  depth-fog density (main.tscn uses 1.0)
##   haze_begin float depth-fog start distance
##   wind      [speed, amount] for the props' sway (prop_field.gd set_wind)
##   particles / particle_color  as for underground themes (not on Low)
## Tints go through theme_tint.gd, which re-applies them each time the sky
## cycle rewrites a colour, so the two never fight or compound.
extends RefCounted

const ThemeFx = preload("theme_fx.gd")
const ThemeTint = preload("theme_tint.gd")
const PROP_FIELD := "res://scripts/props/prop_field.gd"

const KEYS := ["sun_tint", "sky_tint", "fog_tint", "haze", "haze_begin", "wind"]


static func apply(game: Node, th: Dictionary, low: bool) -> void:
	if not KEYS.any(func(k: String) -> bool: return th.has(k)) and str(th["particles"]).is_empty():
		return
	var we := game.get_node_or_null("WorldEnvironment") as WorldEnvironment
	var env: Environment = we.environment if we != null else null
	if env != null:
		if th.has("haze"):
			env.fog_enabled = true
			env.fog_density = float(th["haze"])
		if th.has("haze_begin"):
			env.fog_depth_begin = float(th["haze_begin"])
		env.glow_enabled = env.glow_enabled and not low
	var tint := ThemeTint.new()
	tint.name = "ThemeTint"
	tint.setup(game, env, th)
	game.add_child(tint)
	# Loaded at run time: the wind hook is optional on the prop side.
	var pf: GDScript = load(PROP_FIELD)
	if th.has("wind") and pf.get_script_method_list().any(func(m: Dictionary) -> bool: return m["name"] == "set_wind"):
		var w: Array = th["wind"]
		pf.call("set_wind", float(w[0]), float(w[1]))
	var rig := game.get("camera_rig") as Node3D
	if not low and rig != null:
		ThemeFx.add_particles(rig, th)
