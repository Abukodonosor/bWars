## Major: an outsized soldier.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builder does the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/insect_builder.gd")

const SPEC := {"kind": "ant", "key": "ant_major", "scale": 1.65, "soldier": true,
	"head": Vector3(0.23, 0.16, 0.2), "mandible": 1.7, "gaster": Vector3(0.2, 0.17, 0.25)}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.ant(spec, team)
