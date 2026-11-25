## Worker ant (tier 1, plain): the base caste, gathers and builds. Balanced heart-shaped head, blade mandibles, no armour.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/ant_anatomy.gd")

const SPEC := {"kind": "ant", "key": "ant_worker", "attack_anim": "worker_nip", "scale": 1.0, "tier": 1}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team)
