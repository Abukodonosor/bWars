## Scolopendra Warlord (Warlord level-5 form): longer and faster, swollen
## venom sacs glowing orange along both flanks, longer claws, dorsal spines,
## a five-horn crest.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/centipede_anatomy.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")

const SPEC := {"kind": "centipede", "key": "hero_centipede_warlord_hybrid", "attack_anim": "matriarch_hybrid_lash", "scale": 1.6, "tier": 3,
	"segs": 16, "seg_len": 0.165, "width": 0.19, "height": 0.095, "leg_len": 0.4, "leg_r": 0.025, "claws": 1.8, "ultimate": 0.65,
	"spikes": 0.08, "dorsal": 0.07, "horns": 5, "horn_len": 0.2, "glow": Color("ff7a2f"), "band_every": 2, "tail_segs": 2,
	"head": Vector3(0.21, 0.1, 0.14), "undulate": 0.07, "sac": Color(1.0, 0.48, 0.18),
	"colors": {"body": Color(0.06, 0.02, 0.02), "head": Color(0.68, 0.08, 0.03), "tail": Color(0.62, 0.1, 0.03),
	"leg": Color(0.9, 0.5, 0.08), "plate": Color(0.16, 0.05, 0.04)}}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team, _deco)


## Venom sacs along the flanks of every third segment.
static func _deco(b, bones: Dictionary, _sp: Dictionary) -> void:
	var segs: Array = bones.segs
	for i in range(1, segs.size() - 2, 3):
		for sx in [-1.0, 1.0]:
			b.add(segs[i], Kit.ellipsoid(Vector3(bones.w[i] * 0.28, bones.h[i] * 0.6, bones.L * 0.4), Callable(), 0.8, 7, 9), "sac",
					Transform3D(Basis.IDENTITY, Vector3(sx * bones.w[i] * 1.0, bones.h[i] * 0.3, 0)))
