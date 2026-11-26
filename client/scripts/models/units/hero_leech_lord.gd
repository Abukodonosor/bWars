## Leech Lord hero (PLACEHOLDER id for a future leech faction): a huge glossy ringed leech with suckers at both ends.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/leech_anatomy.gd")

const SPEC := {"kind": "leech", "key": "hero_leech_lord", "attack_anim": "leech_latch", "scale": 1.8}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team)
