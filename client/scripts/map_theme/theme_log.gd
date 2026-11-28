## Rotting log: soft decaying wood, mossy bark walls, mushrooms, beetle
## galleries; damp green haze and floating spores.
extends RefCounted

const DATA := {
	"underground": true, "background": Color(0.015, 0.02, 0.01),
	"ambient": Color(0.3, 0.34, 0.22), "ambient_energy": 0.5,
	"top_light": Color(0.75, 0.85, 0.6), "top_energy": 0.3,
	"fog": Color(0.12, 0.16, 0.08), "fog_density": 0.01, "fog_explored": Color(0.02, 0.035, 0.015),
	"exposure": 1.05, "lights": [Color(1.0, 0.72, 0.4), Color(0.55, 1.0, 0.6), Color(0.4, 0.95, 0.8)],
	"light_energy": 1.5, "light_range": 16.0,
	"particles": "spores", "particle_color": Color(0.75, 0.95, 0.55, 0.6),
	"pattern": 5, "pattern_tint": Color(0.6, 0.5, 0.35), "wet": 0.5,
}
