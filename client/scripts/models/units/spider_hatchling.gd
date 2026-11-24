## Hatchling: a small spiderling.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builder does the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/insect_builder.gd")

const SPEC := {"kind": "spider", "key": "spider_hatchling", "scale": 0.7}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.spider(spec, team)
