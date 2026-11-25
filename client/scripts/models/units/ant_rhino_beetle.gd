## Rhino beetle (ant capital, tier 3): its own beetle body plan: domed pronotum, great curved head horn, team-plated elytra with a gold seam, short thick legs.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/beetle_anatomy.gd")

const SPEC := {"kind": "beetle", "key": "ant_rhino_beetle", "attack_anim": "beetle_horn_toss", "scale": 1.8, "tier": 3, "horn": 1.1}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team)
