## Matriarch (hero): an outsized trapdoor spider.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builder does the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/insect_builder.gd")

const SPEC := {"kind": "spider", "key": "hero_matriarch_spider", "scale": 2.0, "fighter": true,
	"abdomen": Vector3(0.36, 0.32, 0.42)}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.spider(spec, team)
