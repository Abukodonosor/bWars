## Widow: a trapdoor body with a bulbous abdomen.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builder does the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/insect_builder.gd")

const SPEC := {"kind": "spider", "key": "spider_widow", "scale": 1.3, "fighter": true,
	"abdomen": Vector3(0.36, 0.33, 0.42)}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.spider(spec, team)
