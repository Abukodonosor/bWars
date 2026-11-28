## Inside a tree: a hollow trunk with bark walls, growth rings in the
## heartwood floor, sap pools, amber drips and knot-hole light shafts.
extends RefCounted

const DATA := {
	"underground": true, "background": Color(0.025, 0.015, 0.008),
	"ambient": Color(0.4, 0.3, 0.2), "ambient_energy": 0.5,
	"top_light": Color(1.0, 0.88, 0.62), "top_energy": 0.35,
	"fog": Color(0.2, 0.15, 0.09), "fog_density": 0.008, "fog_explored": Color(0.04, 0.028, 0.015),
	"exposure": 1.05, "lights": [Color(1.0, 0.75, 0.42), Color(1.0, 0.85, 0.55), Color(1.0, 0.6, 0.2)],
	"light_energy": 1.5, "light_range": 18.0,
	"particles": "dust", "particle_color": Color(1.0, 0.85, 0.55, 0.45),
	"pattern": 2, "pattern_tint": Color(0.62, 0.45, 0.28), "wet": 0.15,
}
