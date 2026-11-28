## Anthill: a packed-soil dome with layered chambers (soil strata in the
## walls), pebbles, larvae, warm lamp light and falling grit.
extends RefCounted

const DATA := {
	"underground": true, "background": Color(0.025, 0.017, 0.01),
	"ambient": Color(0.4, 0.3, 0.2), "ambient_energy": 0.5,
	"top_light": Color(0.95, 0.8, 0.6), "top_energy": 0.28,
	"fog": Color(0.2, 0.14, 0.09), "fog_density": 0.009, "fog_explored": Color(0.04, 0.027, 0.015),
	"exposure": 1.05, "lights": [Color(1.0, 0.7, 0.4), Color(1.0, 0.78, 0.5), Color(1.0, 0.65, 0.3)],
	"light_energy": 1.5, "light_range": 17.0,
	"particles": "dust", "particle_color": Color(0.7, 0.55, 0.4, 0.5),
	"pattern": 3, "pattern_tint": Color(0.72, 0.6, 0.45), "wet": 0.1,
}
