## Light keys for the four clock phases (docs/DAYNIGHT.md) and the blend
## between them. Dusk and dawn are passed through: the first half of dusk
## goes day -> dusk tones, the second half dusk -> night, and dawn mirrors
## it (night -> dawn -> day), so the warm twilight peaks mid-phase.
## Night keeps a floor of moonlight (blue, never black) so the map stays
## playable: the art direction asks for moonlight blue, not darkness.
extends RefCounted

const KEYS := {
	"day": {
		"light_color": Color(1.0, 0.92, 0.8), "light_energy": 1.35,
		"fill_color": Color(0.55, 0.66, 0.95), "fill_energy": 0.28,
		"ambient_color": Color(0.62, 0.66, 0.78), "ambient_energy": 0.55,
		"sky_top": Color(0.32, 0.5, 0.78), "sky_horizon": Color(0.78, 0.74, 0.62),
		"fog_color": Color(0.66, 0.7, 0.8), "exposure": 0.98, "night": 0.0,
	},
	"dusk": {
		"light_color": Color(1.0, 0.52, 0.26), "light_energy": 1.05,
		"fill_color": Color(0.62, 0.45, 0.8), "fill_energy": 0.32,
		"ambient_color": Color(0.7, 0.5, 0.5), "ambient_energy": 0.45,
		"sky_top": Color(0.26, 0.24, 0.48), "sky_horizon": Color(0.98, 0.5, 0.26),
		"fog_color": Color(0.78, 0.5, 0.42), "exposure": 1.1, "night": 0.35,
	},
	"night": {
		# Moonlight: cold blue key with a floor energy, a brighter blue fill.
		"light_color": Color(0.55, 0.68, 1.0), "light_energy": 0.42,
		"fill_color": Color(0.3, 0.42, 0.85), "fill_energy": 0.3,
		"ambient_color": Color(0.26, 0.33, 0.58), "ambient_energy": 0.42,
		"sky_top": Color(0.03, 0.05, 0.13), "sky_horizon": Color(0.1, 0.14, 0.28),
		"fog_color": Color(0.16, 0.2, 0.36), "exposure": 1.25, "night": 1.0,
	},
	"dawn": {
		"light_color": Color(1.0, 0.68, 0.5), "light_energy": 0.95,
		"fill_color": Color(0.6, 0.6, 0.9), "fill_energy": 0.3,
		"ambient_color": Color(0.62, 0.55, 0.62), "ambient_energy": 0.45,
		"sky_top": Color(0.3, 0.36, 0.62), "sky_horizon": Color(1.0, 0.66, 0.48),
		"fog_color": Color(0.78, 0.62, 0.6), "exposure": 1.1, "night": 0.4,
	},
}

## Floor for the key light at night (user: moonlight with a minimum brightness).
const MIN_MOON_ENERGY := 0.3


## Blended key for `phase` at `t` (0..1 through that phase).
static func sample(phase: String, t: float) -> Dictionary:
	match phase:
		"dusk":
			return blend(KEYS.day, KEYS.dusk, t * 2.0) if t < 0.5 else blend(KEYS.dusk, KEYS.night, t * 2.0 - 1.0)
		"dawn":
			return blend(KEYS.night, KEYS.dawn, t * 2.0) if t < 0.5 else blend(KEYS.dawn, KEYS.day, t * 2.0 - 1.0)
		"night":
			return KEYS.night
	return KEYS.day


static func blend(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var k := smoothstep(0.0, 1.0, clampf(t, 0.0, 1.0))
	var out := {}
	for key: String in a:
		var va: Variant = a[key]
		out[key] = (va as Color).lerp(b[key], k) if va is Color else lerpf(va, b[key], k)
	return out
