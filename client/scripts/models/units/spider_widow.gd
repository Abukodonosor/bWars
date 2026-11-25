## Widow (ranged venom, tier 2): glossy black, a big round shiny abdomen with the red hourglass, long thin glossy legs held high.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/spider_anatomy.gd")

const SPEC := {"kind": "spider", "key": "spider_widow", "attack_anim": "widow_rear_bite", "scale": 1.3, "tier": 2, "attack": "ranged", "pro": Vector3(0.85, 0.9, 0.85),
	"abd": Vector3(0.3, 0.3, 0.32), "abd_shape": "round", "pattern": "hourglass", "legs": [1.35, 1.15, 1.0, 1.3],
	"leg_thick": 0.75, "hair": 0.0, "knee": 1.35,
	"palette": {"body": Color(0.03, 0.025, 0.03), "abdomen": Color(0.03, 0.02, 0.025), "leg": Color(0.03, 0.025, 0.03),
		"band": Color(0.03, 0.025, 0.03)}}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team)
