## Queen Ant, Mother of the Colony (hero): huge pale swollen abdomen with floating plates, gold crown, wing stubs, an egg clutch, head held high.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/ant_anatomy.gd")

const SPEC := {"kind": "ant", "key": "hero_queen_ant", "attack_anim": "queen_royal_strike", "scale": 1.9, "tier": 3, "head": Vector3(0.19, 0.14, 0.18),
	"crown": true, "wings": "stubs", "egg_sac": true, "gaster": Vector3(0.36, 0.3, 0.55), "gaster_style": "physogastric",
	"thorax": 1.25, "legs": 1.1, "stance": 0.36, "head_pitch": 0.25}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team)
