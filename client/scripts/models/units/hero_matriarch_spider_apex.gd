## Matriarch apex form (hero evolution, level 10): the largest spider: humped rune-covered abdomen, very hairy heavy legs, raking fangs, both front legs raised, veil and crown.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/spider_anatomy.gd")

const SPEC := {"kind": "spider", "key": "hero_matriarch_spider_apex", "attack_anim": "matriarch_apex_crush", "scale": 2.4, "tier": 3, "pro": Vector3(1.4, 1.3, 1.3),
	"abd": Vector3(0.42, 0.38, 0.5), "humps": true, "pattern": "runes", "crown": true, "veil": true, "raise_front": 1.0,
	"eyes": "cluster", "eye_glow": 3.0, "legs": [1.35, 1.2, 1.1, 1.25], "leg_thick": 1.6, "hair": 2.5, "fang": 2.0, "rake": true,
	"palette": {"body": Color(0.08, 0.04, 0.1), "abdomen": Color(0.12, 0.05, 0.14), "leg": Color(0.08, 0.04, 0.1),
		"band": Color(0.6, 0.2, 0.7)}}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team)
