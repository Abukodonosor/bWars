## Map themes: one small data file per theme, theme_<id>.gd, holding a
## `const DATA` dictionary. Adding a theme = adding that file (and naming it in
## a map's "theme" field); tools/validate_maps.py checks the file exists.
## Missing keys fall back to DEFAULTS, an unknown theme to meadow.
##
## Keys:
##   underground   bool   true: no sun, no sky; the day/night cycle stops driving the light
##   background    Color  clear colour (underground)
##   ambient, ambient_energy        flat ambient light
##   top_light, top_energy          soft shadowless light from above (the Fill light)
##   fog, fog_density               depth haze colour and density
##   fog_explored  Color  fog-of-war tint over explored cells
##   exposure      float  tonemap exposure
##   lights        Array[Color]  point-light colours: [bases, centre, crystal side caves]
##   light_energy, light_range      point lights (never cast shadows)
##   glow          bool   bloom on emissive props (not on the Low tier)
##   particles     String "", "drip", "dust", "spores", "fireflies" or "sparkle" (not on Low)
##   particle_color Color
##   pattern, pattern_tint, wet     terrain pattern (theme_pattern.gd)
##   night_glow    float  eyes and bioluminescent sacs glow (0 day .. 1 night)
##   floor_gain, wall_gain  terrain brightness on floors / on walls and cliffs (underground)
## Open-air themes only (theme_outdoor.gd; absent = untouched, as meadow):
##   sun_tint, sky_tint, fog_tint   Color multipliers on the day/night light
##   haze, haze_begin               depth-fog density and start distance
##   wind          [speed, amount]  prop sway
extends RefCounted

const DayNightCurve = preload("res://scripts/day_night_curve.gd")

const DIR := "res://scripts/map_theme/theme_%s.gd"
const DEFAULTS := {
	"underground": false, "background": Color(0.02, 0.02, 0.03), "ambient": Color(0.3, 0.3, 0.35),
	"ambient_energy": 0.5, "top_light": Color(0.7, 0.75, 0.9), "top_energy": 0.25,
	"fog": Color(0.1, 0.12, 0.15), "fog_density": 0.006, "fog_explored": Color(0.02, 0.025, 0.04),
	"exposure": 1.0, "lights": [Color(1.0, 0.7, 0.4)], "light_energy": 1.6, "light_range": 16.0,
	"glow": true, "particles": "", "particle_color": Color(0.8, 0.8, 0.8, 0.6),
	"pattern": 0, "pattern_tint": Color(1, 1, 1), "wet": 0.0, "night_glow": 1.0,
	"floor_gain": 1.0, "wall_gain": 1.0,
}
## Underground floors stay at least this share of the meadow day brightness
## (theme_apply.gd raises the ambient if a theme falls short).
const MIN_SHARE_OF_DAY := 0.55

static var _cache: Dictionary = {}


## The theme's data merged over DEFAULTS, with "id" set.
static func get_theme(id: String) -> Dictionary:
	if _cache.has(id):
		return _cache[id]
	var path := DIR % id
	var data: Dictionary = {}
	if id.is_valid_ascii_identifier() and ResourceLoader.exists(path):
		var script := load(path) as GDScript
		if script != null:
			data = script.get_script_constant_map().get("DATA", {})
	if data.is_empty() and id != "meadow":
		push_warning("map theme '%s' not found, using meadow" % id)
		return get_theme("meadow")
	var out := DEFAULTS.duplicate()
	out.merge(data, true)
	out["id"] = id
	_cache[id] = out
	return out


## An underground theme's scene brightness as a share of the meadow day key,
## by the day/night curve's own formula (the top fill counts as the key).
static func share_of_day(th: Dictionary) -> float:
	var k := {"light_energy": th["top_energy"], "light_color": th["top_light"], "fill_energy": 0.0,
		"fill_color": Color.BLACK, "ambient_energy": th["ambient_energy"], "ambient_color": th["ambient"],
		"exposure": th["exposure"]}
	return DayNightCurve.brightness(k) / DayNightCurve.brightness(DayNightCurve.KEYS["day"])
