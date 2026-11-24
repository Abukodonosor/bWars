## Bee worker (PLACEHOLDER id, bees are not in data): pollen baskets, flies.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builder does the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/flyer_builder.gd")

const SPEC := {"kind": "bee", "key": "bee_worker", "scale": 1.0, "air": true}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.bee(spec, team)
