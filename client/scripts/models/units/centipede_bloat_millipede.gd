## Bloat Millipede (tier 2 kamikaze): a short fat millipede, its ring
## segments swollen and translucent with yellow-green toxic fluid glowing
## inside, rows of tiny legs; a dark rim between the bloated rings.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/centipede_anatomy.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")

const SPEC := {"kind": "millipede", "key": "centipede_bloat_millipede", "attack_anim": "broodling_nibble", "scale": 1.0, "tier": 2,
	"plan": "millipede", "segs": 7, "seg_len": 0.15, "width": 0.2, "height": 0.19, "leg_len": 0.15, "leg_r": 0.014,
	"leg_every": 2, "fringe": 2, "taper": Vector2(0.4, 0.45), "head": Vector3(0.14, 0.12, 0.09), "antenna": 0.16,
	"band_every": 0, "tail_segs": 0, "sac": Color(0.75, 0.95, 0.2), "undulate": 0.02,
	"colors": {"body": Color(0.3, 0.33, 0.12), "head": Color(0.18, 0.16, 0.08), "leg": Color(0.35, 0.3, 0.15),
	"plate": Color(0.15, 0.14, 0.08)}}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team, _deco)


## Translucent toxic bladders swelling out of every ring.
static func _deco(b, bones: Dictionary, _sp: Dictionary) -> void:
	var segs: Array = bones.segs
	for i in segs.size():
		var w: float = bones.w[i]
		var h: float = bones.h[i]
		b.add(segs[i], Kit.ellipsoid(Vector3(w * 1.08, h * 1.05, bones.L * 0.5), Callable(), 0.9, 10, 14), "sac",
				Transform3D(Basis.IDENTITY, Vector3(0, h * 0.08, 0)))
