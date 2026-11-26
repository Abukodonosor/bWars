## Stone Centipede (tier 2 ambusher, burrows): compact, chestnut-brown and
## heavily plated, short sturdy legs, a broad flat head, rock dust and pebbles
## on its back plates (team colour on the plates).
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/centipede_anatomy.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")

const SPEC := {"kind": "centipede", "key": "centipede_lithobius", "attack_anim": "trapdoor_ambush_lunge", "scale": 1.15, "tier": 2,
	"segs": 9, "seg_len": 0.17, "width": 0.21, "height": 0.11, "leg_len": 0.25, "leg_r": 0.03, "claws": 1.1, "ultimate": 0.22,
	"spikes": 0.06, "head": Vector3(0.25, 0.09, 0.12), "tail_segs": 1, "band_every": 0, "taper": Vector2(0.05, 0.2),
	"glow": Color("5cffb0"), "colors": {"body": Color(0.3, 0.15, 0.07), "head": Color(0.36, 0.17, 0.07),
	"tail": Color(0.32, 0.16, 0.07), "leg": Color(0.45, 0.28, 0.14), "plate": Color(0.28, 0.16, 0.09)}}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team, _deco)


## Rock dust: a few pebbles stuck on the back plates.
static func _deco(b, bones: Dictionary, _sp: Dictionary) -> void:
	var segs: Array = bones.segs
	for i in range(1, segs.size(), 2):
		var w: float = bones.w[i]
		var h: float = bones.h[i]
		for k in 2:
			var sx := -1.0 if (i + k) % 2 == 0 else 1.0
			b.add(segs[i], Kit.ellipsoid(Vector3(w * 0.16, h * 0.2, w * 0.13), Callable(), 0.7, 5, 6), "rock",
					Transform3D(Basis(Vector3.UP, i * 0.7), Vector3(sx * w * (0.35 + 0.2 * k), h * 0.75, (k - 0.5) * w * 0.3)))
