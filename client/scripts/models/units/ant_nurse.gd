## Nurse Ant (healer, tier 1): a worker body with a pale, softly glowing green brood-fluid gaster.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/ant_anatomy.gd")

const SPEC := {"kind": "ant", "key": "ant_nurse", "attack_anim": "nurse_fluid_spit", "scale": 1.05, "tier": 1,
	"head": Vector3(0.14, 0.11, 0.13), "head_shape": "round", "mandible": 0.7,
	"gaster": Vector3(0.26, 0.24, 0.32), "gaster_style": "sac", "glow": Color(0.45, 1.0, 0.55)}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team)
