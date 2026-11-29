## Cave: wet stone and packed earth, rock-wall cliffs, cool haze, warm lamps
## at the bases, teal and amber crystals glowing in the side caves, dust drips.
extends RefCounted

## Brightness (themes.gd checks it): ambient plus the soft shadowless top
## fill keep the floor near 60% of the meadow day value; point lights are
## accents. Floor / wall gains make tunnels read (walls darker than floor).
const AMBIENT_ENERGY := 0.65
const TOP_ENERGY := 0.55
const EXPOSURE := 1.12
const FOG_DENSITY := 0.004
const LIGHT_ENERGY := 2.4
const FLOOR_GAIN := 1.4
const WALL_GAIN := 0.55

const DATA := {
	"underground": true, "floor_gain": FLOOR_GAIN, "wall_gain": WALL_GAIN, "background": Color(0.01, 0.015, 0.02),
	"ambient": Color(0.5, 0.54, 0.6), "ambient_energy": AMBIENT_ENERGY,
	"top_light": Color(0.8, 0.85, 0.95), "top_energy": TOP_ENERGY,
	"fog": Color(0.34, 0.4, 0.46), "fog_density": FOG_DENSITY, "fog_explored": Color(0.05, 0.07, 0.09),
	"exposure": EXPOSURE, "lights": [Color(1.0, 0.68, 0.36), Color(0.35, 0.95, 0.85), Color(0.3, 0.9, 0.85)],
	"light_energy": LIGHT_ENERGY, "light_range": 17.0,
	"particles": "drip", "particle_color": Color(0.7, 0.8, 0.85, 0.55),
	"pattern": 4, "pattern_tint": Color(1.25, 1.2, 1.12), "wet": 0.8,
}
