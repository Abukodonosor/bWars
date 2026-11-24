## Queen (hero): oversized soldier with a long gaster until the queen model exists.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builder does the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/insect_builder.gd")

const SPEC := {"kind": "ant", "key": "hero_queen_ant", "scale": 1.9, "soldier": true,
	"head": Vector3(0.21, 0.15, 0.19), "mandible": 1.55, "gaster": Vector3(0.27, 0.22, 0.38)}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.ant(spec, team)
