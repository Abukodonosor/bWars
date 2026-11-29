## Mushroom grove: a glowing fungal forest at dusk. Blue and amber caps glow
## (bloom on), spores rise, moss and mud underfoot, little wind under the caps.
extends RefCounted

## Brightness: open air keeps the sun and the day/night cycle; these only
## tint them. Tints keep luminance near 1 (never darker than ~0.9 of meadow)
## and the depth haze stays at most 1.2 x the meadow haze (main.tscn 1.0).
const SUN_TINT := Color(0.9, 0.88, 1.0)
const SKY_TINT := Color(0.88, 0.9, 1.04)
const HAZE := 1.2

const DATA := {
	"underground": false, "glow": true,
	"sun_tint": SUN_TINT, "sky_tint": SKY_TINT, "fog_tint": Color(0.6, 0.7, 0.95),
	"haze": HAZE, "haze_begin": 28.0, "wind": [0.6, 0.4],
	"particles": "spores", "particle_color": Color(0.55, 0.95, 1.0, 0.75),
	"pattern": 0, "wet": 0.3, "night_glow": 1.4,
}
