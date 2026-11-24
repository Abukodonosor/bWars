## Soldier ant: big head, long toothed mandibles, armoured crest and propodeal spines.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builder does the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/insect_builder.gd")

const SPEC := {"kind": "ant", "key": "ant_soldier", "scale": 1.3, "soldier": true,
	"head": Vector3(0.21, 0.15, 0.19), "mandible": 1.55, "gaster": Vector3(0.2, 0.17, 0.25)}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.ant(spec, team)
