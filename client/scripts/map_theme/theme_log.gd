## Rotting log: soft decaying wood, mossy bark walls, mushrooms, beetle
## galleries; damp green haze and floating spores.
extends RefCounted

## Brightness (themes.gd checks it): ambient plus the soft shadowless top
## fill keep the floor near 60% of the meadow day value; point lights are
## accents. Floor / wall gains make tunnels read (walls darker than floor).
const AMBIENT_ENERGY := 0.65
const TOP_ENERGY := 0.55
const EXPOSURE := 1.12
const FOG_DENSITY := 0.004
const LIGHT_ENERGY := 2.1
const FLOOR_GAIN := 1.25
const WALL_GAIN := 0.62

const DATA := {
	"underground": true, "floor_gain": FLOOR_GAIN, "wall_gain": WALL_GAIN, "background": Color(0.015, 0.02, 0.01),
	"ambient": Color(0.5, 0.55, 0.42), "ambient_energy": AMBIENT_ENERGY,
	"top_light": Color(0.85, 0.95, 0.75), "top_energy": TOP_ENERGY,
	"fog": Color(0.3, 0.36, 0.24), "fog_density": FOG_DENSITY, "fog_explored": Color(0.04, 0.06, 0.03),
	"exposure": EXPOSURE, "lights": [Color(1.0, 0.72, 0.4), Color(0.55, 1.0, 0.6), Color(0.4, 0.95, 0.8)],
	"light_energy": LIGHT_ENERGY, "light_range": 16.0,
	"particles": "spores", "particle_color": Color(0.75, 0.95, 0.55, 0.6),
	"pattern": 5, "pattern_tint": Color(0.6, 0.5, 0.35), "wet": 0.5,
}
