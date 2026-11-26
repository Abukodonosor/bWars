## Centipede Warlord (hero, agility assassin): a giant Scolopendra warlord,
## crimson head with a three-horn crest, black war-painted plates with team
## bands every other segment and gold rims, long venom claws, glowing ocelli
## and side spots, scythe-like tail legs.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/centipede_anatomy.gd")

const SPEC := {"kind": "centipede", "key": "hero_centipede_warlord", "attack_anim": "queen_hybrid_slash", "scale": 1.5, "tier": 3,
	"segs": 14, "seg_len": 0.16, "width": 0.18, "height": 0.09, "leg_len": 0.38, "leg_r": 0.024, "claws": 1.5, "ultimate": 0.55,
	"spikes": 0.07, "horns": 3, "horn_len": 0.16, "glow": Color("5cffb0"), "band_every": 2, "tail_segs": 2,
	"head": Vector3(0.2, 0.1, 0.13), "undulate": 0.06,
	"colors": {"body": Color(0.04, 0.03, 0.03), "head": Color(0.55, 0.05, 0.04), "tail": Color(0.5, 0.05, 0.04),
	"leg": Color(0.85, 0.55, 0.1), "plate": Color(0.12, 0.05, 0.05)}}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team)
