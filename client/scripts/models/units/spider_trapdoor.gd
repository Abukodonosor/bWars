## Trapdoor spider: heavy chelicerae with a digging rake, thick spiny legs.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builder does the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/insect_builder.gd")

const SPEC := {"kind": "spider", "key": "spider_trapdoor", "scale": 1.4, "fighter": true,
	"abdomen": Vector3(0.3, 0.26, 0.36)}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.spider(spec, team)
