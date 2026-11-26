## Symbiote Grub (centipede worker, heals): a fat pale-cream C-shaped larva,
## soft and wrinkled, a living green fungus-worm coiled over its back like a
## scarf (faint glow), stubby legs. Clearly not a centipede.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/larva_anatomy.gd")

const SPEC := {"kind": "larva", "key": "centipede_grub", "attack_anim": "worker_nip", "scale": 1.0, "tier": 1,
	"length": 0.62, "girth": Vector2(0.17, 0.15), "curl": 0.9, "symbiont": "scarf"}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team)
