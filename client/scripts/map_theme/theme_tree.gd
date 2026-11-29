## Inside a tree: a hollow trunk with bark walls, growth rings in the
## heartwood floor, sap pools, amber drips and knot-hole light shafts.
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
	"underground": true, "floor_gain": FLOOR_GAIN, "wall_gain": WALL_GAIN, "background": Color(0.025, 0.015, 0.008),
	"ambient": Color(0.6, 0.52, 0.42), "ambient_energy": AMBIENT_ENERGY,
	"top_light": Color(1.0, 0.9, 0.7), "top_energy": TOP_ENERGY,
	"fog": Color(0.4, 0.33, 0.24), "fog_density": FOG_DENSITY, "fog_explored": Color(0.07, 0.05, 0.03),
	"exposure": EXPOSURE, "lights": [Color(1.0, 0.75, 0.42), Color(1.0, 0.85, 0.55), Color(1.0, 0.6, 0.2)],
	"light_energy": LIGHT_ENERGY, "light_range": 18.0,
	"particles": "dust", "particle_color": Color(1.0, 0.85, 0.55, 0.45),
	"pattern": 2, "pattern_tint": Color(0.62, 0.45, 0.28), "wet": 0.15,
}
