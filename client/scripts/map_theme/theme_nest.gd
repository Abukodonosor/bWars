## Insect nest: warm brown earth tunnels, resin and wax walls with a
## honeycomb on walls and ceiling, egg clusters, fungus gardens, soft amber light.
extends RefCounted

## Brightness (themes.gd checks it): ambient plus the soft shadowless top
## fill keep the floor near 60% of the meadow day value; point lights are
## accents. Floor / wall gains make tunnels read (walls darker than floor).
const AMBIENT_ENERGY := 0.65
const TOP_ENERGY := 0.55
const EXPOSURE := 1.12
const FOG_DENSITY := 0.004
const LIGHT_ENERGY := 2.2
const FLOOR_GAIN := 1.35
const WALL_GAIN := 0.6

const DATA := {
	"underground": true, "floor_gain": FLOOR_GAIN, "wall_gain": WALL_GAIN, "background": Color(0.03, 0.015, 0.005),
	"ambient": Color(0.62, 0.5, 0.38), "ambient_energy": AMBIENT_ENERGY,
	"top_light": Color(1.0, 0.85, 0.65), "top_energy": TOP_ENERGY,
	"fog": Color(0.42, 0.32, 0.22), "fog_density": FOG_DENSITY, "fog_explored": Color(0.08, 0.05, 0.03),
	"exposure": EXPOSURE, "lights": [Color(1.0, 0.72, 0.38), Color(1.0, 0.62, 0.25), Color(0.95, 0.8, 0.45)],
	"light_energy": LIGHT_ENERGY, "light_range": 18.0,
	"particles": "dust", "particle_color": Color(0.85, 0.65, 0.4, 0.5),
	"pattern": 1, "pattern_tint": Color(1.35, 1.05, 0.55), "wet": 0.2,
}
