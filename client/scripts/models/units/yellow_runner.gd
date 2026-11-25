## Runner (yellow ants, mutated worker, tier 2): sleek and fast: long legs, high stance, long antennae, trap-jaw sickle mandibles, small gaster.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/ant_anatomy.gd")

const SPEC := {"kind": "ant", "key": "yellow_runner", "attack_anim": "runner_double_snap", "scale": 1.1, "tier": 2, "head": Vector3(0.13, 0.11, 0.15),
	"head_shape": "round", "mandible": 1.1, "jaws": "sickle", "legs": 1.35, "thorax_len": 1.15, "antenna": 1.25,
	"stance": 0.34, "gaster": Vector3(0.17, 0.15, 0.24)}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team)
