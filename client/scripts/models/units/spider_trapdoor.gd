## Trapdoor spider (ambusher, tier 2): a stocky digger: wide high carapace, short thick legs held low, huge chelicerae with a digging rake, small flat abdomen.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/spider_anatomy.gd")

const SPEC := {"kind": "spider", "key": "spider_trapdoor", "attack_anim": "trapdoor_ambush_lunge", "scale": 1.35, "tier": 2, "pro": Vector3(1.2, 1.25, 1.1),
	"abd": Vector3(0.24, 0.18, 0.27), "abd_shape": "flat", "pattern": "none", "legs": [0.8, 0.75, 0.75, 0.85],
	"leg_thick": 1.45, "knee": 0.7, "hair": 1.0, "fang": 1.7, "rake": true, "eyes": "tiny", "stance": 0.2,
	"palette": {"body": Color(0.12, 0.07, 0.05), "abdomen": Color(0.16, 0.1, 0.07), "leg": Color(0.12, 0.07, 0.05),
		"band": Color(0.2, 0.12, 0.08)}}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team)
