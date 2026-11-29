## Desert: warm sand and dry cracked earth under a bright, hazy sun; dunes,
## bleached bones and cacti; drifting dust and a steady dry wind.
extends RefCounted

## Brightness: open air keeps the sun and the day/night cycle; these only
## tint them. Tints keep luminance near 1 (never darker than ~0.9 of meadow)
## and the depth haze stays at most 1.2 x the meadow haze (main.tscn 1.0).
const SUN_TINT := Color(1.08, 0.98, 0.82)
const SKY_TINT := Color(1.1, 1.0, 0.82)
const HAZE := 1.1

const DATA := {
	"underground": false,
	"sun_tint": SUN_TINT, "sky_tint": SKY_TINT, "fog_tint": Color(1.2, 1.02, 0.78),
	"haze": HAZE, "haze_begin": 38.0, "wind": [1.6, 0.6],
	"particles": "dust", "particle_color": Color(0.92, 0.8, 0.6, 0.35),
	"pattern": 0, "night_glow": 0.8,
}
