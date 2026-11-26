## Giant tarantula (spider capital, tier 3): huge, dense hair, heavy black legs with orange knee bands, big fangs, ornate carapace.
## Unit model script: SPEC is read by model_registry.unit_spec(); the shared
## anatomy builds the geometry (cached per shape).
extends RefCounted

const Anatomy := preload("res://scripts/models/spider_anatomy.gd")

const SPEC := {"kind": "spider", "key": "spider_giant_tarantula", "attack_anim": "tarantula_slam_bite", "scale": 2.3, "tier": 3, "pro": Vector3(1.3, 1.2, 1.2),
	"abd": Vector3(0.34, 0.3, 0.38), "pattern": "bands", "legs": [1.1, 1.0, 0.95, 1.1], "leg_thick": 1.8, "knee": 0.9,
	"hair": 3.0, "fang": 2.0, "stance": 0.26,
	"palette": {"body": Color(0.08, 0.06, 0.05), "abdomen": Color(0.09, 0.07, 0.06), "leg": Color(0.07, 0.05, 0.04),
		"band": Color(0.85, 0.4, 0.12)}}


static func build(spec: Dictionary, team: Color) -> Node3D:
	return Anatomy.build(spec, team)
