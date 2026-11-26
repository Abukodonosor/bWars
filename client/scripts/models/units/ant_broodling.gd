## Broodling (tier 1): a freshly hatched callow worker, small, pale and soft, oversized head, short legs.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/ant_anatomy.gd")

const SPEC := {"kind": "ant", "key": "ant_broodling", "attack_anim": "broodling_nibble", "scale": 0.72, "tier": 1, "head": Vector3(0.18, 0.13, 0.16),
	"head_shape": "round", "legs": 0.85, "mandible": 0.8, "gaster": Vector3(0.19, 0.17, 0.24),
	"palette": {"body": Color(0.55, 0.42, 0.3), "head": Color(0.5, 0.38, 0.27), "gaster": Color(0.6, 0.48, 0.34),
		"leg": Color(0.6, 0.47, 0.34)}}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team)
