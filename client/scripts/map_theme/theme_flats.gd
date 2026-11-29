## Crystal flats: pale salt-and-gravel plains with crystal-veined boulders
## under a cool, clear light; crystal dust sparkles in the air.
extends RefCounted

## Brightness: open air keeps the sun and the day/night cycle; these only
## tint them. Tints keep luminance near 1 (never darker than ~0.9 of meadow)
## and the depth haze stays at most 1.2 x the meadow haze (main.tscn 1.0).
const SUN_TINT := Color(0.96, 0.99, 1.08)
const SKY_TINT := Color(0.94, 1.0, 1.1)
const HAZE := 0.85

const DATA := {
	"underground": false,
	"sun_tint": SUN_TINT, "sky_tint": SKY_TINT, "fog_tint": Color(0.9, 1.0, 1.12),
	"haze": HAZE, "haze_begin": 55.0, "wind": [1.1, 0.5],
	"particles": "sparkle", "particle_color": Color(0.75, 0.95, 1.0, 0.9),
	"pattern": 0, "night_glow": 1.1,
}
