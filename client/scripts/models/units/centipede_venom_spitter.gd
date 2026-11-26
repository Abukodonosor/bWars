## Venom Spitter (tier 1 ranged, anti-air): a slimmer, shorter centipede
## rearing its front up like a cobra, swollen orange venom glands behind the
## head, a glowing droplet at the claws; team colour on the raised front.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/centipede_anatomy.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")

const SPEC := {"kind": "centipede", "key": "centipede_venom_spitter", "attack_anim": "spitter_acid", "scale": 0.95, "tier": 1,
	"segs": 9, "seg_len": 0.15, "width": 0.13, "height": 0.075, "leg_len": 0.3, "leg_r": 0.019, "claws": 1.0, "ultimate": 0.25,
	"rear": 0.55, "spikes": 0.02, "glow": Color("ff7a2f"), "tail_segs": 1, "band_every": 2, "ranged": true,
	"sac": Color(1.0, 0.48, 0.18), "colors": {"body": Color(0.16, 0.13, 0.05), "head": Color(0.75, 0.38, 0.06),
	"tail": Color(0.3, 0.2, 0.05), "leg": Color(0.7, 0.45, 0.1)}}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team, _deco)


## Swollen venom glands on both sides of the reared front segment.
static func _deco(b, bones: Dictionary, _sp: Dictionary) -> void:
	var w: float = bones.w[0]
	var h: float = bones.h[0]
	for sx in [-1.0, 1.0]:
		b.add(bones.body, Kit.ellipsoid(Vector3(w * 0.45, h * 0.75, w * 0.6), Callable(), 0.8, 8, 10), "sac",
				Transform3D(Basis.IDENTITY, Vector3(sx * w * 0.75, h * 0.5, -w * 0.2)))
