## Acid spitter: worker with a swollen, glowing acid gaster.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builder does the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/insect_builder.gd")

const SPEC := {"kind": "ant", "key": "ant_spitter", "scale": 1.15, "gaster": Vector3(0.26, 0.23, 0.33),
	"gaster_glow": Color(0.55, 0.9, 0.2)}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.ant(spec, team)
