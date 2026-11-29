## Swamp: mud, moss and still water under a green-grey haze; cattails and
## mangrove roots; fireflies drift low over the water.
extends RefCounted

## Brightness: open air keeps the sun and the day/night cycle; these only
## tint them. Tints keep luminance near 1 (never darker than ~0.9 of meadow)
## and the depth haze stays at most 1.2 x the meadow haze (main.tscn 1.0).
const SUN_TINT := Color(0.94, 1.0, 0.9)
const SKY_TINT := Color(0.92, 1.0, 0.92)
const HAZE := 1.15

const DATA := {
	"underground": false,
	"sun_tint": SUN_TINT, "sky_tint": SKY_TINT, "fog_tint": Color(0.78, 0.92, 0.76),
	"haze": HAZE, "haze_begin": 30.0, "wind": [0.9, 0.7],
	"particles": "fireflies", "particle_color": Color(0.85, 1.0, 0.45, 0.9),
	"pattern": 4, "pattern_tint": Color(0.7, 0.78, 0.62), "wet": 0.7, "night_glow": 1.0,
}
