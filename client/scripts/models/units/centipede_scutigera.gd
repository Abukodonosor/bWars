## House Centipede (tier 2 skirmisher, Scutigera): a short striped
## grey-yellow body on fifteen pairs of extremely long, thin, banded legs and
## very long antennae and tail legs; ghostly and fast. Team colour on the
## dorsal stripes.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/centipede_anatomy.gd")

const SPEC := {"kind": "centipede", "key": "centipede_scutigera", "attack_anim": "runner_double_snap", "scale": 1.0, "tier": 2,
	"segs": 15, "seg_len": 0.06, "width": 0.1, "height": 0.07, "leg_len": 0.62, "leg_r": 0.011, "claws": 0.6, "ultimate": 0.9,
	"antenna": 0.95, "beads": 22, "hip_h": 0.2, "tail_segs": 0, "band_every": 1, "stride": 0.55, "wave": 0.07,
	"glow": Color("5cffb0"), "leg_bands": 30.0, "taper": Vector2(0.3, 0.3),
	"head": Vector3(0.09, 0.07, 0.07), "colors": {"body": Color(0.55, 0.5, 0.36), "head": Color(0.5, 0.45, 0.3),
	"tail": Color(0.5, 0.45, 0.32), "leg": Color(0.72, 0.66, 0.48), "plate": Color(0.35, 0.3, 0.2)}}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team)
