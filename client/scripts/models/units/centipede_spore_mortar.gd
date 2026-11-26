## Spore Mortar (tier 3 siege): a broad, slow millipede carrying a huge
## cracked puffball fungus on its back like a mortar barrel, the opening up
## and forward with gold spore glow; team colour on the side plates.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/centipede_anatomy.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")

const SPEC := {"kind": "millipede", "key": "centipede_spore_mortar", "attack_anim": "fire_spitter_burst", "scale": 1.5, "tier": 3,
	"plan": "millipede", "segs": 10, "seg_len": 0.14, "width": 0.24, "height": 0.16, "leg_len": 0.18, "leg_r": 0.016,
	"leg_every": 2, "fringe": 2, "taper": Vector2(0.25, 0.4), "head": Vector3(0.18, 0.13, 0.1), "antenna": 0.2,
	"band_every": 0, "tail_segs": 0, "undulate": 0.01, "ranged": true,
	"colors": {"body": Color(0.24, 0.2, 0.16), "head": Color(0.2, 0.16, 0.12), "leg": Color(0.4, 0.33, 0.24),
	"plate": Color(0.3, 0.24, 0.18)}}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team, _deco)


## The puffball barrel on the middle segment: a cracked dome open at the
## top-front, spores glowing inside, crack lines on the shell.
static func _deco(b, bones: Dictionary, _sp: Dictionary) -> void:
	var mid: int = bones.segs[4]
	var h: float = bones.h[4]
	var shell := Kit.lathe(PackedVector2Array([Vector2(0.2, 0.0), Vector2(0.32, 0.12), Vector2(0.34, 0.3), Vector2(0.26, 0.48),
			Vector2(0.15, 0.56), Vector2(0.13, 0.6)]), 16, 0.06, 11)
	var xf := Transform3D(Basis(Vector3.RIGHT, 0.45), Vector3(0, h * 0.7, 0.0))
	b.add(mid, shell, "fungus", xf)
	b.add(mid, Kit.ellipsoid(Vector3(0.12, 0.03, 0.12), Callable(), 1.0, 6, 10), "spore", xf * Transform3D(Basis.IDENTITY, Vector3(0, 0.58, 0)))
	for k in 5:
		var a := k * TAU / 5.0 + 0.3
		var path := PackedVector3Array([Vector3(cos(a) * 0.33, 0.15, sin(a) * 0.33), Vector3(cos(a + 0.15) * 0.33, 0.32, sin(a + 0.15) * 0.33),
				Vector3(cos(a) * 0.22, 0.5, sin(a) * 0.22)])
		b.add(mid, Kit.tube(path, PackedFloat32Array([0.012, 0.012, 0.008]), 4), "spore", xf)
