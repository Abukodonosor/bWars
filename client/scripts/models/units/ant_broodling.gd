## Broodling: a small worker. Placeholder until it has its own model.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builder does the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/insect_builder.gd")

const SPEC := {"kind": "ant", "key": "ant_broodling", "scale": 0.7}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.ant(spec, team)
