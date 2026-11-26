## Weaver (web shooter, tier 2): an orb-weaver: small silvery body, tall humped yellow-black abdomen, very long thin banded legs, big spinnerets trailing silk.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/spider_anatomy.gd")

const SPEC := {"kind": "spider", "key": "spider_weaver", "attack_anim": "weaver_web_shot", "scale": 1.25, "tier": 2, "attack": "ranged", "pro": Vector3(0.8, 0.8, 0.8),
	"abd": Vector3(0.27, 0.3, 0.36), "abd_shape": "tall", "humps": true, "pattern": "bands", "legs": [1.5, 1.35, 0.9, 1.25],
	"leg_thick": 0.7, "hair": 0.4, "knee": 1.3, "spinnerets": 1.8, "silk_trail": true, "eyes": "tiny",
	"palette": {"body": Color(0.7, 0.68, 0.62), "abdomen": Color(0.85, 0.65, 0.12), "leg": Color(0.12, 0.1, 0.08),
		"band": Color(0.8, 0.55, 0.15)}}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team)
