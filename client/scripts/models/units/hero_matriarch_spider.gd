## Matriarch Spider (hero): large and ornate: glowing team runes on the abdomen, front legs raised, a silk veil, a crown and a cluster of glowing eyes.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/spider_anatomy.gd")

const SPEC := {"kind": "spider", "key": "hero_matriarch_spider", "attack_anim": "matriarch_veil_strike", "scale": 2.0, "tier": 3, "pro": Vector3(1.25, 1.2, 1.2),
	"abd": Vector3(0.38, 0.34, 0.44), "pattern": "runes", "crown": true, "veil": true, "raise_front": 0.8, "eyes": "cluster",
	"eye_glow": 2.0, "legs": [1.3, 1.1, 1.0, 1.15], "leg_thick": 1.3, "hair": 1.5, "fang": 1.5,
	"palette": {"body": Color(0.1, 0.06, 0.12), "abdomen": Color(0.14, 0.08, 0.16), "leg": Color(0.1, 0.06, 0.12),
		"band": Color(0.5, 0.35, 0.6)}}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team)
