## Silk Slinger (spider siege catapult, tier 3; docs/UNIT_ROSTER.md): a
## heavy-bodied spider anchored low on thick rear legs, a glowing silk ball
## held in a teal silk sling above the fangs. Rears back and whips the sling
## forward; the ball reloads during recovery. Slings silk shells in a high
## arc.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/spider_anatomy.gd")

const SPEC := {"kind": "spider", "key": "spider_silk_slinger", "attack_anim": "slinger_sling", "scale": 1.7, "tier": 3,
	"attack": "ranged", "sling": true, "pro": Vector3(1.15, 1.1, 1.1), "abd": Vector3(0.36, 0.3, 0.4),
	"pattern": "bands", "legs": [1.0, 0.95, 1.1, 1.25], "leg_thick": 1.5, "knee": 0.85, "hair": 1.2, "fang": 1.2,
	"stance": 0.19, "eyes": "wolf",
	"palette": {"body": Color(0.18, 0.2, 0.22), "abdomen": Color(0.22, 0.24, 0.26), "leg": Color(0.16, 0.18, 0.2),
		"band": Color(0.31, 0.89, 0.82)}}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team)
