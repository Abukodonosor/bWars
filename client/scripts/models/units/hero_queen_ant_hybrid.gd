## Queen hybrid form (hero evolution, level 5): winged and armoured, leaner and faster: folded wings, plated gaster, long legs, sickle jaws.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/ant_anatomy.gd")

const SPEC := {"kind": "ant", "key": "hero_queen_ant_hybrid", "attack_anim": "queen_hybrid_slash", "scale": 2.0, "tier": 3, "head": Vector3(0.18, 0.13, 0.18),
	"crown": true, "wings": "folded", "gaster": Vector3(0.26, 0.21, 0.36), "legs": 1.25, "thorax_len": 1.15,
	"jaws": "sickle", "mandible": 1.3, "spikes": 2, "stance": 0.36, "head_pitch": 0.15}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team)
