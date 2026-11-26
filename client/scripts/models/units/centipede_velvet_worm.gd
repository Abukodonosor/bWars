## Velvet Worm (tier 2 trapper, Onychophora): a soft velvety
## caterpillar-like body of creased rings on stubby conical legs, two white
## slime nozzles beside the head; dark blue-grey with orange dots.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/centipede_anatomy.gd")

const SPEC := {"kind": "velvet", "key": "centipede_velvet_worm", "attack_anim": "weaver_web_shot", "scale": 1.0, "tier": 2,
	"plan": "velvet", "segs": 12, "seg_len": 0.1, "width": 0.11, "height": 0.09, "leg_len": 0.12, "leg_r": 0.028,
	"taper": Vector2(0.25, 0.45), "head": Vector3(0.1, 0.08, 0.08), "antenna": 0.28, "beads": 9, "band_every": 4,
	"tail_segs": 0, "ranged": true, "undulate": 0.08, "stride": 0.2,
	"colors": {"body": Color(0.18, 0.2, 0.28), "head": Color(0.2, 0.22, 0.3), "tail": Color(0.18, 0.2, 0.28),
	"leg": Color(0.22, 0.24, 0.3)}}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team)
