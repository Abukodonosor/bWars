## Under a stone: a low flat ceiling over damp soil, roots poking through,
## pill-bug tunnels; cool grey light leaking in from the rim.
extends RefCounted

const DATA := {
	"underground": true, "background": Color(0.015, 0.016, 0.018),
	"ambient": Color(0.3, 0.31, 0.33), "ambient_energy": 0.5,
	"top_light": Color(0.7, 0.75, 0.82), "top_energy": 0.3,
	"fog": Color(0.14, 0.15, 0.16), "fog_density": 0.009, "fog_explored": Color(0.025, 0.027, 0.03),
	"exposure": 1.05, "lights": [Color(1.0, 0.72, 0.45), Color(0.75, 0.85, 1.0), Color(0.35, 0.9, 0.85)],
	"light_energy": 1.5, "light_range": 17.0,
	"particles": "drip", "particle_color": Color(0.6, 0.65, 0.7, 0.5),
	"pattern": 4, "pattern_tint": Color(0.5, 0.45, 0.4), "wet": 0.6,
}
