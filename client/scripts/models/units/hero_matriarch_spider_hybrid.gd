## Matriarch hybrid form (hero evolution, level 5): leaner and swifter: long high-kneed legs, tall abdomen with runes, silver armour, veil.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/spider_anatomy.gd")

const SPEC := {"kind": "spider", "key": "hero_matriarch_spider_hybrid", "attack_anim": "matriarch_hybrid_lash", "scale": 2.1, "tier": 3, "pro": Vector3(1.1, 1.1, 1.15),
	"abd": Vector3(0.3, 0.28, 0.42), "abd_shape": "tall", "pattern": "runes", "crown": true, "veil": true, "raise_front": 0.5,
	"eyes": "cluster", "eye_glow": 2.4, "legs": [1.5, 1.3, 1.15, 1.35], "leg_thick": 1.1, "knee": 1.3, "hair": 0.8, "fang": 1.4,
	"palette": {"body": Color(0.14, 0.14, 0.18), "abdomen": Color(0.18, 0.17, 0.22), "leg": Color(0.13, 0.13, 0.17),
		"band": Color(0.75, 0.75, 0.85)}}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team)
