## Cocoon Tender (area healer, tier 2): a broad, hairy spider with a tall silk-wrapped abdomen and heavy spinnerets.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/spider_anatomy.gd")

const SPEC := {"kind": "spider", "key": "spider_cocoon_tender", "attack_anim": "cocoon_spin", "scale": 1.3, "tier": 2,
	"abd": Vector3(0.28, 0.3, 0.34), "abd_shape": "tall", "humps": true, "spinnerets": 2.0, "silk_trail": true,
	"hair": 0.5, "pattern": "bands", "palette": {"body": Color(0.62, 0.58, 0.5), "abdomen": Color(0.95, 0.93, 0.86),
		"leg": Color(0.5, 0.46, 0.4), "band": Color(0.75, 0.9, 0.65)}}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team)
