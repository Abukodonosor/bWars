## Symbiote Medic (single-target healer): a grub fully overgrown by its
## symbiont, hunched under a pulsing green fungal bulb, two thin
## sap-dripping tendrils reaching forward.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/larva_anatomy.gd")

const SPEC := {"kind": "larva", "key": "centipede_symbiote_medic", "attack_anim": "nurse_fluid_spit", "scale": 1.05, "tier": 1,
	"length": 0.7, "girth": Vector2(0.19, 0.17), "curl": 1.3, "symbiont": "bulb", "tendrils": true,
	"colors": {"body": Color(0.72, 0.76, 0.6)}}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team)
