## Acid spitter (mutated worker, tier 2): small round head, slim thorax, a hugely swollen veined acid sac glowing green.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/ant_anatomy.gd")

const SPEC := {"kind": "ant", "key": "ant_spitter", "attack_anim": "spitter_acid", "scale": 1.15, "tier": 2, "head": Vector3(0.14, 0.11, 0.13),
	"head_shape": "round", "mandible": 0.8, "thorax": 0.95, "gaster": Vector3(0.28, 0.26, 0.35), "gaster_style": "sac",
	"glow": Color(0.55, 0.95, 0.2)}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team)
