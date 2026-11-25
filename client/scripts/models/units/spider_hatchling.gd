## Hatchling (tier 1): a pale, soft juvenile: big head end, small round abdomen, short legs, tiny eyes.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/spider_anatomy.gd")

const SPEC := {"kind": "spider", "key": "spider_hatchling", "attack_anim": "hatchling_nip", "scale": 0.65, "tier": 1, "pro": Vector3(1.1, 1.1, 1.05),
	"abd": Vector3(0.18, 0.16, 0.2), "abd_shape": "round", "legs": 0.8, "hair": 0.3, "eyes": "tiny", "pattern": "none",
	"palette": {"body": Color(0.7, 0.62, 0.5), "abdomen": Color(0.8, 0.72, 0.58), "leg": Color(0.72, 0.64, 0.52),
		"band": Color(0.72, 0.64, 0.52)}}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team)
