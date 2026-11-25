## Bee fighter (PLACEHOLDER id): armoured thorax, long barbed stinger.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/flyer_builder.gd")

const SPEC := {"kind": "bee", "key": "bee_fighter", "attack_anim": "bee_fighter_dive_sting", "scale": 1.25, "fighter": true, "air": true}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.bee(spec, team)
