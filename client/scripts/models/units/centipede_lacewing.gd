## Lacewing (tier 2 area healer, air, Chrysoperla): a slender pale-green
## body under huge clear net-veined wings held like a roof, golden glowing
## eyes, long antennae, a golden glow on the abdomen tip.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/winged_anatomy.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")

const SPEC := {"kind": "lacewing", "key": "centipede_lacewing", "attack_anim": "jelly_sac_squeeze", "scale": 1.2, "tier": 2,
	"air": true, "thorax": Vector3(0.07, 0.065, 0.11), "abdomen": Vector3(0.05, 0.045, 0.42), "abd_segs": 7,
	"head": Vector3(0.06, 0.05, 0.05), "eye": 0.7, "wing": 0.62, "wing_w": 0.34, "hind": 0.92, "roof": 0.55,
	"antenna": 0.5, "leg_len": 0.13, "flap_hz": 9.0, "flap_amp": 0.6, "veins": 1.0, "wing_alpha": 0.32,
	"wing_tint": Color(0.75, 1.0, 0.8), "eye_glow": Color(1.0, 0.78, 0.2), "glow": Color(1.0, 0.82, 0.3),
	"colors": {"body": Color(0.45, 0.75, 0.32), "abdomen": Color(0.5, 0.8, 0.38), "leg": Color(0.55, 0.78, 0.4)}}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team, _deco)


## Golden glow at the abdomen tip (its healing pulse) and a team-painted
## saddle on the thorax.
static func _deco(b, bones: Dictionary, _sp: Dictionary) -> void:
	var ab: Vector3 = bones.abd
	b.add(bones.abdomen, Kit.ellipsoid(Vector3.ONE * ab.x * 0.7, Callable(), 1.0, 6, 8), "glow",
			Transform3D(Basis.IDENTITY, Vector3(0, 0, ab.z)))
