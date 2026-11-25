## Jelly Carrier (area healer, tier 2): a sturdy worker hauling a swollen amber sac of royal jelly.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/ant_anatomy.gd")

const SPEC := {"kind": "ant", "key": "ant_jelly_carrier", "attack_anim": "jelly_sac_squeeze", "scale": 1.12, "tier": 2,
	"head": Vector3(0.15, 0.12, 0.14), "head_shape": "round", "mandible": 0.7, "thorax": 1.05,
	"gaster": Vector3(0.3, 0.26, 0.36), "gaster_style": "sac", "glow": Color(1.0, 0.82, 0.3)}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team)
