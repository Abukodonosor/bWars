## Evolution finish: the chitin shader parameters for a unit's tier, so each
## evolution step reads on the body (user style order):
##   T1  dull matte bronze: low metal, rough, no sparkle
##   T2  polished metal plates: metallic, glossy, sparkle on plates
##   T3  ornate chrome: near-mirror plates, glowing seam runes, pulsing glow
## Plates (body, head, gaster, armour, trim, mandibles) get the finish;
## joints (legs) stay dark and soft so plates pop against them.
## Merged over the anatomy's own material extras (cached per params, so
## units of one kind and tier still share materials).
extends RefCounted

const PLATE := {
	1: {"metallic": 0.6, "roughness": 0.4, "clearcoat": 0.5, "specular": 0.5, "rim": 0.3, "sparkle": 0.0},
	2: {"metallic": 0.78, "roughness": 0.28, "clearcoat": 0.9, "specular": 0.75, "rim": 0.45, "sparkle": 0.5},
	3: {"metallic": 0.9, "roughness": 0.2, "clearcoat": 1.0, "specular": 0.9, "rim": 0.55, "sparkle": 1.0},
}
const JOINT := {"metallic": 0.15, "roughness": 0.62, "clearcoat": 0.15, "specular": 0.35, "rim": 0.25}
## Emissive accents per tier: pulse amount and eye/sac energy multiplier.
const PULSE := {1: 0.15, 2: 0.25, 3: 0.4}
const GLOW_GAIN := {1: 1.0, 2: 1.3, 3: 1.7}


static func tier_of(spec: Dictionary) -> int:
	return clampi(int(spec.get("tier", 1)), 1, 3)


## Extras for a plate material at `tier`; `seam` lights T3 runes (only on
## the big plates, `runes` true).
static func plate(tier: int, seam: Color, runes := false) -> Dictionary:
	var out: Dictionary = (PLATE[tier] as Dictionary).duplicate()
	if tier >= 3 and runes:
		out.seams = 0.8
		out.seam_color = seam
	return out


static func joint() -> Dictionary:
	return JOINT.duplicate()


## `extra` with the finish merged over it (finish wins), for I._chitin().
static func mix(extra: Dictionary, finish: Dictionary) -> Dictionary:
	var out := extra.duplicate()
	out.merge(finish, true)
	return out


## Pulse extras for emissive accents (eyes, sacs) at `tier`.
static func pulse(tier: int) -> Dictionary:
	return {"glow_pulse": PULSE[tier]}
