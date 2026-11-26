## Armored Millipede (tier 3 tank): a giant cylindrical millipede of thick
## dark-grey ring plates with pale team-coloured edges, hundreds of small
## legs (fringes plus stepping pairs), a blunt rounded head; gold-rimmed
## plates at tier 3.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/centipede_anatomy.gd")

const SPEC := {"kind": "millipede", "key": "centipede_armored_millipede", "attack_anim": "beetle_horn_toss", "scale": 1.6, "tier": 3,
	"plan": "millipede", "segs": 16, "seg_len": 0.13, "width": 0.19, "height": 0.18, "leg_len": 0.17, "leg_r": 0.016,
	"leg_every": 2, "fringe": 3, "taper": Vector2(0.2, 0.4), "head": Vector3(0.17, 0.15, 0.11), "antenna": 0.2,
	"band_every": 0, "tail_segs": 0, "undulate": 0.015, "dorsal": 0.05,
	"colors": {"body": Color(0.16, 0.16, 0.17), "head": Color(0.12, 0.12, 0.13), "leg": Color(0.42, 0.38, 0.32),
	"plate": Color(0.62, 0.58, 0.5), "under": Color(0.1, 0.1, 0.1)}}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team)
