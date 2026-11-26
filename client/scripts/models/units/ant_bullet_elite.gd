## Bullet ant elite (PLACEHOLDER id, not in data yet): the dreaded stinger: dark, tall, armoured, a pointed gaster ending in a sting.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/ant_anatomy.gd")

const SPEC := {"kind": "ant", "key": "ant_bullet_elite", "attack_anim": "bullet_sting", "scale": 1.45, "tier": 3, "head": Vector3(0.19, 0.15, 0.19),
	"head_shape": "square", "mandible": 1.2, "thorax": 1.15, "legs": 1.1, "spikes": 2, "gaster": Vector3(0.2, 0.17, 0.3),
	"gaster_style": "stinger", "stance": 0.33,
	"palette": {"body": Color(0.22, 0.09, 0.05), "head": Color(0.18, 0.07, 0.04), "gaster": Color(0.12, 0.05, 0.03),
		"leg": Color(0.2, 0.08, 0.05)}}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team)
