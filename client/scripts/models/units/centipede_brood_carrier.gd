## Brood Carrier (tier 3 support aura): a mother centipede raised high like
## a banner arch over a clutch of glowing pearly eggs held under her body,
## long antennae up; team colour on the arch segments, gold-edged plates.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/centipede_anatomy.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")

const SPEC := {"kind": "centipede", "key": "centipede_brood_carrier", "attack_anim": "widow_rear_bite", "scale": 1.2, "tier": 3,
	"segs": 11, "seg_len": 0.15, "width": 0.16, "height": 0.08, "leg_len": 0.42, "leg_r": 0.02, "claws": 0.9, "ultimate": 0.3,
	"hip_h": 0.3, "antenna": 0.7, "spikes": 0.03, "band_every": 2, "tail_segs": 1, "glow": Color("5cffb0"),
	"colors": {"body": Color(0.12, 0.08, 0.12), "head": Color(0.5, 0.15, 0.2), "tail": Color(0.45, 0.14, 0.18),
	"leg": Color(0.6, 0.5, 0.35), "plate": Color(0.2, 0.12, 0.18)}}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team, _deco)


## The egg clutch hugged against her underside.
static func _deco(b, bones: Dictionary, _sp: Dictionary) -> void:
	var segs: Array = bones.segs
	var rng := RandomNumberGenerator.new()
	rng.seed = 17
	for i in range(2, 8):
		for k in 3:
			var r := rng.randf_range(0.045, 0.06)
			b.add(segs[i], Kit.ellipsoid(Vector3(r, r * 0.9, r * 1.15), Callable(), 0.9, 8, 10), "egg",
					Transform3D(Basis.IDENTITY, Vector3((k - 1) * 0.08 + rng.randf_range(-0.02, 0.02), -bones.h[i] - r * 0.6, rng.randf_range(-0.04, 0.04))))
