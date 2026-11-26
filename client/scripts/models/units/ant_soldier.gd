## Soldier ant (mutated worker, tier 2): armoured, team plates on thorax/head/gaster, broad head with long toothed blade mandibles, thick legs, a pair of spines.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/ant_anatomy.gd")

const SPEC := {"kind": "ant", "key": "ant_soldier", "attack_anim": "soldier_bite", "scale": 1.3, "tier": 2, "head": Vector3(0.21, 0.15, 0.19),
	"mandible": 1.5, "jaws": "blade", "thorax": 1.2, "leg_thick": 1.25, "spikes": 1, "spike_len": 0.08,
	"gaster": Vector3(0.2, 0.17, 0.25)}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team)
