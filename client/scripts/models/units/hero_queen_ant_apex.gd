## Queen apex form (hero evolution, level 10): the largest ant: massive spiked armour, crushing jaws, a glowing amber stinger abdomen, folded wings, crown.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/ant_anatomy.gd")

const SPEC := {"kind": "ant", "key": "hero_queen_ant_apex", "attack_anim": "queen_apex_slam", "scale": 2.3, "tier": 3, "head": Vector3(0.24, 0.17, 0.22),
	"head_shape": "square", "crown": true, "wings": "folded", "gaster": Vector3(0.3, 0.24, 0.42), "gaster_style": "stinger",
	"glow": Color(1.0, 0.72, 0.25), "jaws": "crusher", "mandible": 1.6, "spikes": 3, "spike_len": 0.16, "thorax": 1.35,
	"legs": 1.2, "stance": 0.36}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team)
