## Spiderling (tier 1): the base wolf spider: brown, hairy, team folium chevrons on the abdomen.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/spider_anatomy.gd")

const SPEC := {"kind": "spider", "key": "spider_spiderling", "attack_anim": "spiderling_fang", "scale": 1.0, "tier": 1}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team)
