## Thousand-Leg Tyrant (Warlord level-10 form): a towering armoured
## centipede twenty segments long, a seven-horn crown, great dorsal spines,
## gold-edged plates, enormous claws, a mane of extra legs (fringes) along
## its whole body and a wide scythe tail.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/centipede_anatomy.gd")

const SPEC := {"kind": "centipede", "key": "hero_centipede_warlord_apex", "attack_anim": "matriarch_apex_crush", "scale": 1.75, "tier": 3,
	"segs": 20, "seg_len": 0.17, "width": 0.22, "height": 0.11, "leg_len": 0.44, "leg_r": 0.028, "claws": 2.0, "ultimate": 0.8,
	"spikes": 0.12, "dorsal": 0.13, "horns": 7, "horn_len": 0.26, "glow": Color("5cffb0"), "band_every": 2, "tail_segs": 3,
	"head": Vector3(0.25, 0.12, 0.16), "undulate": 0.08, "wave_len": 8.0, "fringe": 1,
	"colors": {"body": Color(0.05, 0.02, 0.03), "head": Color(0.45, 0.03, 0.05), "tail": Color(0.5, 0.04, 0.05),
	"leg": Color(0.75, 0.45, 0.1), "plate": Color(0.22, 0.05, 0.06)}}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team)
