## Segmentling (summon): a severed chunk of four centipede segments still
## crawling on its own legs, the torn front end glowing green.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/centipede_anatomy.gd")

const SPEC := {"kind": "centipede", "key": "centipede_segmentling", "attack_anim": "hatchling_nip", "scale": 0.9, "tier": 1,
	"plan": "chunk", "segs": 4, "seg_len": 0.15, "width": 0.16, "height": 0.08, "leg_len": 0.3, "leg_r": 0.02,
	"ultimate": 0.3, "spikes": 0.03, "band_every": 2, "tail_segs": 1, "taper": Vector2(0.0, 0.3),
	"head": Vector3(0.15, 0.075, 0.08), "glow": Color("5cffb0")}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team)
