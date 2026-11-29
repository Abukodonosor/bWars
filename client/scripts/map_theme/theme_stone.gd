## Under a stone: a low flat ceiling over damp soil, roots poking through,
## pill-bug tunnels; cool grey light leaking in from the rim.
extends RefCounted

## Brightness (themes.gd checks it): ambient plus the soft shadowless top
## fill keep the floor near 60% of the meadow day value; point lights are
## accents. Floor / wall gains make tunnels read (walls darker than floor).
const AMBIENT_ENERGY := 0.65
const TOP_ENERGY := 0.55
const EXPOSURE := 1.12
const FOG_DENSITY := 0.004
const LIGHT_ENERGY := 2.1
const FLOOR_GAIN := 1.35
const WALL_GAIN := 0.58

const DATA := {
	"underground": true, "floor_gain": FLOOR_GAIN, "wall_gain": WALL_GAIN, "background": Color(0.015, 0.016, 0.018),
	"ambient": Color(0.52, 0.53, 0.56), "ambient_energy": AMBIENT_ENERGY,
	"top_light": Color(0.85, 0.88, 0.95), "top_energy": TOP_ENERGY,
	"fog": Color(0.34, 0.35, 0.37), "fog_density": FOG_DENSITY, "fog_explored": Color(0.05, 0.05, 0.06),
	"exposure": EXPOSURE, "lights": [Color(1.0, 0.72, 0.45), Color(0.75, 0.85, 1.0), Color(0.35, 0.9, 0.85)],
	"light_energy": LIGHT_ENERGY, "light_range": 17.0,
	"particles": "drip", "particle_color": Color(0.6, 0.65, 0.7, 0.5),
	"pattern": 4, "pattern_tint": Color(1.2, 1.15, 1.08), "wet": 0.6,
}
