## Silk Healer (healer, tier 1): a slim pale spider with long spinnerets and a cream silk-banded abdomen.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/spider_anatomy.gd")

const SPEC := {"kind": "spider", "key": "spider_silk_healer", "attack_anim": "silk_wrap_bind", "scale": 1.12, "tier": 1,
	"abd": Vector3(0.22, 0.2, 0.26), "abd_shape": "round", "spinnerets": 1.6, "silk_trail": true, "pattern": "bands",
	"eyes": "tiny", "palette": {"body": Color(0.82, 0.78, 0.7), "abdomen": Color(0.92, 0.9, 0.82),
		"leg": Color(0.7, 0.66, 0.58), "band": Color(0.55, 0.85, 0.6)}}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team)
