## Bombardier Beetle (ant siege catapult, tier 3; docs/UNIT_ROSTER.md): a
## squat round beetle, blue-black shell with orange bands and team stripes
## on the wing cases, a mortar barrel at the abdomen tip pointing up and back
## over a glowing acid sac, steam vents. Heavy slow walk; deploys to fire
## (body settles, sac swells), recoils, and lobs acid shells in a high arc.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/beetle_anatomy.gd")

const SPEC := {"kind": "beetle", "key": "ant_bombardier_beetle", "attack_anim": "bombardier_mortar", "scale": 1.55,
	"tier": 3, "mortar": true, "horn": 0.15, "elytra": Vector3(0.3, 0.22, 0.3), "legs": 0.9}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team)
