## Light keys for the four clock phases (docs/DAYNIGHT.md) and the blend
## between them. Dusk and dawn are passed through: the first half of dusk
## goes day -> dusk tones, the second half dusk -> night, and dawn mirrors
## it (night -> dawn -> day), so the warm twilight peaks mid-phase.
## Night keeps a floor of moonlight (blue, never black) so the map stays
## playable: the art direction asks for moonlight blue, not darkness.
extends RefCounted

## The numbers live in day_night_curve.gd (one table to tune).
const LightCurve := preload("res://scripts/day_night_curve.gd")
const KEYS := LightCurve.KEYS
## Floor for the key light at night (moonlight with a minimum brightness).
const MIN_MOON_ENERGY := LightCurve.MIN_KEY_ENERGY


## Blended key for `phase` at `t` (0..1 through that phase).
static func sample(phase: String, t: float) -> Dictionary:
	return LightCurve.clamp_floor(_sample(phase, t))


static func _sample(phase: String, t: float) -> Dictionary:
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
		if va is Color:
			out[key] = (va as Color).lerp(b[key], k)
		else:
			out[key] = lerpf(va, b[key], k)
	return out
