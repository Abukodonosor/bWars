## Day/night lighting curve: every number to tune in one table. Visibility
## beats realism: dusk and dawn stay warm and bright (>= 75% of day), night
## is a stylised blue that stays clearly readable (>= 60% of day); nothing
## is ever near-black. daynight_palette.gd blends the keys and calls
## clamp_floor(); sky_cycle.gd applies them. With day/night OFF in the match
## options the cycle samples "day" only (fixed bright daytime). The fog of
## war darkens on its own pass (fog_overlay.gdshader), not through this.
extends RefCounted

const KEYS := {
	"day": {
		"light_color": Color(1.0, 0.92, 0.8), "light_energy": 1.35,
		"fill_color": Color(0.55, 0.66, 0.95), "fill_energy": 0.3,
		"ambient_color": Color(0.62, 0.66, 0.78), "ambient_energy": 0.55,
		"sky_top": Color(0.32, 0.5, 0.78), "sky_horizon": Color(0.78, 0.74, 0.62),
		"fog_color": Color(0.66, 0.7, 0.8), "exposure": 0.98, "night": 0.0,
	},
	"dusk": {
		# Orange-gold sun, warm ambient well above 0.6 of day, exposure up.
		"light_color": Color(1.0, 0.7, 0.4), "light_energy": 1.2,
		"fill_color": Color(0.7, 0.55, 0.85), "fill_energy": 0.35,
		"ambient_color": Color(0.8, 0.64, 0.56), "ambient_energy": 0.5,
		"sky_top": Color(0.34, 0.32, 0.56), "sky_horizon": Color(1.0, 0.6, 0.32),
		"fog_color": Color(0.8, 0.6, 0.5), "exposure": 1.08, "night": 0.3,
	},
	"night": {
		# Stylised moonlight: bright blue key and fill, blue ambient.
		"light_color": Color(0.62, 0.74, 1.0), "light_energy": 0.85,
		"fill_color": Color(0.42, 0.54, 0.95), "fill_energy": 0.42,
		"ambient_color": Color(0.46, 0.54, 0.8), "ambient_energy": 0.6,
		"sky_top": Color(0.08, 0.12, 0.26), "sky_horizon": Color(0.2, 0.26, 0.44),
		"fog_color": Color(0.24, 0.3, 0.48), "exposure": 1.25, "night": 1.0,
	},
	"dawn": {
		"light_color": Color(1.0, 0.76, 0.56), "light_energy": 1.15,
		"fill_color": Color(0.64, 0.64, 0.92), "fill_energy": 0.35,
		"ambient_color": Color(0.72, 0.64, 0.7), "ambient_energy": 0.5,
		"sky_top": Color(0.34, 0.4, 0.66), "sky_horizon": Color(1.0, 0.7, 0.52),
		"fog_color": Color(0.8, 0.66, 0.62), "exposure": 1.06, "night": 0.35,
	},
}

## Minimum scene brightness as a share of day: twilight and night floors.
const TWILIGHT_FLOOR := 0.75
const NIGHT_FLOOR := 0.6
## Key light never below this (moon included), and the sun/moon hand-over dip
## keeps at least this share of the key energy.
const MIN_KEY_ENERGY := 0.6
const HANDOVER_DIP := 0.8
const MAX_EXPOSURE := 1.8


## Rough scene brightness of a key: lit by key + fill + ambient, times exposure.
static func brightness(k: Dictionary) -> float:
	var key: float = k.light_energy * (k.light_color as Color).get_luminance()
	var fill: float = k.fill_energy * (k.fill_color as Color).get_luminance()
	var amb: float = k.ambient_energy * (k.ambient_color as Color).get_luminance()
	return (key * 0.6 + fill * 0.4 + amb) * float(k.exposure)


## Floor for a key's "night" value: twilight floor up to dusk, night floor at night.
static func floor_for(night: float) -> float:
	return lerpf(TWILIGHT_FLOOR, NIGHT_FLOOR, smoothstep(0.4, 1.0, night))


## Raises exposure (then ambient) until the key meets its brightness floor.
static func clamp_floor(k: Dictionary) -> Dictionary:
	var out := k.duplicate()
	out.light_energy = maxf(float(out.light_energy), MIN_KEY_ENERGY)
	var want := brightness(KEYS.day) * floor_for(float(out.night))
	var have := brightness(out)
	if have < want and have > 0.0:
		# Exposure first (keeps the colours), ambient for what is left.
		var expo := minf(float(out.exposure) * want / have, MAX_EXPOSURE)
		var left := want / (have * expo / float(out.exposure))
		out.exposure = expo
		out.ambient_energy = float(out.ambient_energy) * maxf(1.0, left)
	return out
