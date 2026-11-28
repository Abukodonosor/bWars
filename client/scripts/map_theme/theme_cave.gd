## Cave: wet stone and packed earth, rock-wall cliffs, cool haze, warm lamps
## at the bases, teal and amber crystals glowing in the side caves, dust drips.
extends RefCounted

const DATA := {
	"underground": true, "background": Color(0.01, 0.015, 0.02),
	"ambient": Color(0.22, 0.28, 0.36), "ambient_energy": 0.45,
	"top_light": Color(0.55, 0.65, 0.8), "top_energy": 0.22,
	"fog": Color(0.12, 0.18, 0.24), "fog_density": 0.012, "fog_explored": Color(0.01, 0.03, 0.045),
	"exposure": 1.1, "lights": [Color(1.0, 0.68, 0.36), Color(0.35, 0.95, 0.85), Color(0.3, 0.9, 0.85)],
	"light_energy": 1.8, "light_range": 17.0,
	"particles": "drip", "particle_color": Color(0.7, 0.8, 0.85, 0.55),
	"pattern": 4, "pattern_tint": Color(0.55, 0.58, 0.62), "wet": 0.8,
}
