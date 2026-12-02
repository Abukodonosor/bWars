## Spider body plans, driven by a spec so each spider has its own build:
## orb-weaver (tiny body, tall humped abdomen, very long banded legs, big
## spinnerets), widow (glossy black sphere, hourglass), trapdoor (stocky,
## short thick legs, huge raking chelicerae), tarantula (huge, hairy, heavy
## banded legs, big fangs), hatchling (pale juvenile), matriarch (ornate,
## raised front legs, silk veil, glowing eye cluster).
##
## Spec keys (optional):
##   pro: Vector3 prosoma scale       abd: Vector3 abdomen radii
##   abd_shape: "oval"|"round"|"tall"|"flat"     humps: bool
##   pattern: "folium"|"hourglass"|"bands"|"runes"|"none"
##   legs: [front, 2nd, 3rd, back] length factors (or one number)
##   leg_thick, knee (knee height, 0.6..1.4), hair (0..3), fang, rake: bool
##   eyes: "wolf"|"jumper"|"cluster"   eye_glow   spinnerets   silk_trail: bool
##   palette: {body, abdomen, leg, band, fang}    tier: 1..3
##   raise_front: 0..1 (front legs held up)       veil: bool   crown: bool
##   stance: body height
extends "res://scripts/models/spider_anatomy/spider_body.gd"


static func build(spec: Dictionary, team: Color) -> Node3D:
	var key := "spider|" + I.shape_key(spec, SHAPE_KEYS)
	var tmpl: Dictionary = I._templates.get(key, {})
	if tmpl.is_empty():
		tmpl = _template(spec)
		I._templates[key] = tmpl
	var pal: Dictionary = FP.spider()
	pal.merge(spec.get("palette", {}), true)
	var hair: float = spec.get("hair", 1.0)
	var glossy: bool = spec.get("abd_shape", "oval") == "round"
	var tier := T.tier_of(spec)
	var plate := T.plate(tier, pal.seam)
	var runes := T.plate(tier, pal.seam, true)
	var mats := {
		"body": I._chitin(pal.body, team, {"fuzz": 0.15 * hair, "fuzz_color": Color(0.7, 0.6, 0.5), "clearcoat": 0.8 if glossy else 0.45,
			"roughness": 0.3 if glossy else 0.5, "striae": 0.4, "striae_freq": 60.0, "pitting": 0.2}.merged(runes, true)),
		"abdomen": I._chitin(pal.abdomen, team, {"fuzz": 0.0 if glossy else 0.25 * hair, "fuzz_color": Color(0.75, 0.62, 0.5),
			"clearcoat": 1.0 if glossy else 0.2, "roughness": 0.12 if glossy else 0.7, "mottling": 0.05 if glossy else 0.25,
			"mottle_scale": 10.0, "pitting": 0.0, "team_plate_mix": 0.9}.merged(plate, true)),
		"leg": I._chitin(pal.leg, team, {"fuzz": 0.18 * hair, "fuzz_color": Color(0.7, 0.6, 0.5), "band_freq": 4.0,
			"band_axis": Vector3(1, 0, 0), "band_strength": 0.6 if spec.get("pattern", "") != "none" else 0.0,
			"band_color": pal.band, "roughness": 0.3 if glossy else 0.55, "clearcoat": 0.8 if glossy else 0.25,
			"pitting": 0.0, "translucency": 0.25}.merged(T.joint(), true)),
		"dark": I._chitin(pal.fang, team, T.mix({"pitting": 0.0}, plate)),
		"bristle": I._chitin(pal.body.darkened(0.3), team, {"roughness": 0.4, "pitting": 0.0, "rim": 0.5,
			"rim_tint": 0.8, "translucency": 0.5}),
		"eye": I._eye(team, float(spec.get("eye_glow", 0.9)) * T.GLOW_GAIN[tier], T.pulse(tier)),
		"armor": I._chitin(pal.body.lerp(Color(0.2, 0.2, 0.22), 0.3), team, {"team_plate_mix": 0.9, "clearcoat": 1.0,
			"pitting": 0.1}.merged(runes, true)),
		"trim": I._chitin(GOLD, team, T.mix({"pitting": 0.0, "rim_tint": 0.9, "team_plate_mix": 0.0}, plate)),
		"mark": Mat.glow(Color(0.95, 0.12, 0.06), 0.6, {"base_color": Color(0.8, 0.08, 0.04), "skinned": true,
			"roughness": 0.15, "clearcoat": 1.0}),
		"rune": Mat.glow(team, 1.2, {"team_glow": "full", "skinned": true, "roughness": 0.3}),
		"silk": Mat.matte(Color(0.85, 0.85, 0.9), {"skinned": true, "translucency": 0.7, "rim": 0.4, "roughness": 0.7}),
	}
	mats.merge(Alien.mats(team, str(spec.get("role_sac", ""))), true)
	var root := I._instance(spec, tmpl, mats)
	var rig := root as Rig
	var lf := _leg_factors(spec)
	var reach: float = (lf[0] + lf[3]) * 0.5
	rig.stride = 0.6 * reach
	rig.step_height = 0.1 * reach
	rig.full_walk_speed = 0.55 * reach
	rig.bob_amp = 0.012
	rig.melee_style = "fang"
	rig.ranged_style = "spit"
	rig.default_kind = str(spec.get("attack", "melee"))
	rig.mandible_open = 0.35
	rig.front_raise = float(spec.get("raise_front", 0.0))
	rig.attack_anim = str(spec.get("attack_anim", ""))
	rig.work_style = "spider"
	if spec.get("veil", false):
		I.add_veil(rig, tmpl)
	if spec.get("sling", false):
		# Siege: anchored and slow; the loaded silk ball rides the head.
		rig.siege = true
		rig.stride = 0.42
		rig.step_height = 0.07
		rig.bob_amp = 0.02
		rig.payload = _add_sling(rig, team)
		rig.muzzle = Vector3(0, 0.7, -0.35)
	rig.finalize()
	return root


## The sling: two taut teal silk bands from the palps up to a glowing silk
## ball held above the fangs. Returned as the rig's payload (hidden when
## fired, reloaded during recovery).
static func _add_sling(rig: Rig, _team: Color) -> Node3D:
	var mount := BoneAttachment3D.new()
	mount.name = "SlingMount"
	rig.skeleton.add_child(mount)
	mount.bone_name = "Head"
	var teal := Color("4fe3d0")
	var band := MeshInstance3D.new()
	band.mesh = I._cached("sling_bands", func() -> Mesh:
		var parts := []
		for sx in [-1.0, 1.0]:
			parts.append([Kit.tube(PackedVector3Array([Vector3(sx * 0.08, -0.02, -0.08), Vector3(sx * 0.05, 0.12, -0.14),
				Vector3(0, 0.22, -0.12)]), PackedFloat32Array([0.012, 0.01, 0.012]), 4, 0.95, false, false)])
		return Kit.merge(parts))
	band.material_override = Mat.glow(teal, 1.2, {"base_color": teal.darkened(0.3)})
	mount.add_child(band)
	var ball := MeshInstance3D.new()
	ball.name = "Payload"
	ball.mesh = I._cached("sling_ball", func() -> Mesh: return Kit.ellipsoid(Vector3.ONE * 0.09, Callable(), 0.9, 10, 12))
	ball.material_override = Mat.glow(teal, 1.6, {"base_color": Color(0.85, 0.95, 0.95), "fuzz": 0.4, "fuzz_color": Color(1, 1, 1),
		"translucency": 0.8})
	ball.position = Vector3(0, 0.24, -0.12)
	mount.add_child(ball)
	return ball
