## Redhead (tier 1 bruiser, Scolopendra heros): a long flat glossy
## black-green chain, orange-red head and tail, yellow legs, big curved venom
## claws dripping orange, team colour on every third segment band.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/centipede_anatomy.gd")

const SPEC := {"kind": "centipede", "key": "centipede_redhead", "attack_anim": "soldier_bite", "scale": 1.0, "tier": 1,
	"segs": 12, "seg_len": 0.16, "width": 0.17, "height": 0.085, "leg_len": 0.34, "leg_r": 0.022, "claws": 1.3, "ultimate": 0.45,
	"spikes": 0.05, "glow": Color("5cffb0"), "tail_segs": 2, "band_every": 3}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team)
