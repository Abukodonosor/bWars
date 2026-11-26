## Major (mutated soldier, tier 3 ornate): a giant square head with short crushing jaws, heavy thorax, gold-trimmed plates, small gaster.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/ant_anatomy.gd")

const SPEC := {"kind": "ant", "key": "ant_major", "attack_anim": "major_crush", "scale": 1.6, "tier": 3, "head": Vector3(0.3, 0.2, 0.26),
	"head_shape": "square", "mandible": 1.6, "jaws": "crusher", "thorax": 1.3, "leg_thick": 1.4, "spikes": 2,
	"gaster": Vector3(0.18, 0.15, 0.22)}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team)
