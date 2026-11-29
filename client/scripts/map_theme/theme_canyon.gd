## Red rock canyon: sandstone mesas and hoodoos, cracked and scorched floors,
## a hot orange light and orange dust in the air.
extends RefCounted

## Brightness: open air keeps the sun and the day/night cycle; these only
## tint them. Tints keep luminance near 1 (never darker than ~0.9 of meadow)
## and the depth haze stays at most 1.2 x the meadow haze (main.tscn 1.0).
const SUN_TINT := Color(1.12, 0.92, 0.74)
const SKY_TINT := Color(1.12, 0.94, 0.8)
const HAZE := 1.1

const DATA := {
	"underground": false,
	"sun_tint": SUN_TINT, "sky_tint": SKY_TINT, "fog_tint": Color(1.3, 0.88, 0.6),
	"haze": HAZE, "haze_begin": 40.0, "wind": [1.4, 0.5],
	"particles": "dust", "particle_color": Color(0.95, 0.6, 0.35, 0.35),
	"pattern": 3, "pattern_tint": Color(1.15, 0.78, 0.55), "night_glow": 0.8,
}
