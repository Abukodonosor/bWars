## Bee Queen hero (PLACEHOLDER id for the future bee faction): long tapering abdomen, crown, big wings.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/flyer_builder.gd")

const SPEC := {"kind": "bee", "key": "hero_bee_queen", "attack_anim": "bee_queen_sting", "scale": 1.6, "queen": true, "air": true}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.bee(spec, team)
