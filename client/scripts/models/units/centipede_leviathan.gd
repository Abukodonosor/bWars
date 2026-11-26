## Leviathan (tier 3 capital): a colossal centipede three times a
## Redhead's length, armoured black-violet segments with ridged team-edged
## plates and gold rims, dorsal spines, a crown of horns, huge forcipules
## dripping orange venom, green-cyan glow spots down both sides. Moves in a
## slow S-curve.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/centipede_anatomy.gd")

const SPEC := {"kind": "centipede", "key": "centipede_leviathan", "attack_anim": "tarantula_slam_bite", "scale": 2.0, "tier": 3,
	"segs": 18, "seg_len": 0.2, "width": 0.27, "height": 0.14, "leg_len": 0.45, "leg_r": 0.03, "claws": 1.6, "ultimate": 0.6,
	"spikes": 0.1, "dorsal": 0.1, "horns": 5, "horn_len": 0.22, "glow": Color("5cffb0"), "band_every": 3, "tail_segs": 2,
	"head": Vector3(0.3, 0.13, 0.17), "undulate": 0.09, "wave_len": 9.0, "stride": 0.45, "wave": 0.09,
	"colors": {"body": Color(0.07, 0.04, 0.1), "head": Color(0.12, 0.05, 0.16), "tail": Color(0.14, 0.05, 0.18),
	"leg": Color(0.3, 0.18, 0.32), "plate": Color(0.15, 0.08, 0.2)}}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team)
