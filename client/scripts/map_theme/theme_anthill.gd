## Anthill: a packed-soil dome with layered chambers (soil strata in the
## walls), pebbles, larvae, warm lamp light and falling grit.
extends RefCounted

## Brightness (themes.gd checks it): ambient plus the soft shadowless top
## fill keep the floor near 60% of the meadow day value; point lights are
## accents. Floor / wall gains make tunnels read (walls darker than floor).
const AMBIENT_ENERGY := 0.65
const TOP_ENERGY := 0.55
const EXPOSURE := 1.12
const FOG_DENSITY := 0.004
const LIGHT_ENERGY := 2.1
const FLOOR_GAIN := 1.3
const WALL_GAIN := 0.6

const DATA := {
	"underground": true, "floor_gain": FLOOR_GAIN, "wall_gain": WALL_GAIN, "background": Color(0.025, 0.017, 0.01),
	"ambient": Color(0.6, 0.52, 0.42), "ambient_energy": AMBIENT_ENERGY,
	"top_light": Color(1.0, 0.88, 0.7), "top_energy": TOP_ENERGY,
	"fog": Color(0.4, 0.32, 0.24), "fog_density": FOG_DENSITY, "fog_explored": Color(0.07, 0.05, 0.03),
	"exposure": EXPOSURE, "lights": [Color(1.0, 0.7, 0.4), Color(1.0, 0.78, 0.5), Color(1.0, 0.65, 0.3)],
	"light_energy": LIGHT_ENERGY, "light_range": 17.0,
	"particles": "dust", "particle_color": Color(0.7, 0.55, 0.4, 0.5),
	"pattern": 3, "pattern_tint": Color(0.72, 0.6, 0.45), "wet": 0.1,
}
