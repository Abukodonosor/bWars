## Fire spitter (red ants, mutated worker, tier 2): spiky red plates with ember rim glow and a long burning orange sac.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/ant_anatomy.gd")

const SPEC := {"kind": "ant", "key": "red_fire_spitter", "attack_anim": "fire_spitter_burst", "scale": 1.15, "tier": 2, "head": Vector3(0.16, 0.12, 0.15),
	"mandible": 0.9, "gaster": Vector3(0.24, 0.22, 0.4), "gaster_style": "sac", "glow": Color(1.0, 0.42, 0.08),
	"spikes": 3, "spike_len": 0.11}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team)
