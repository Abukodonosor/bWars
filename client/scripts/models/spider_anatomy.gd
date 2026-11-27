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
extends RefCounted

const Kit := preload("res://scripts/models/mesh_kit.gd")
const Mat := preload("res://scripts/models/chitin_materials.gd")
const Rig := preload("res://scripts/models/insect_rig.gd")
const SkinB := preload("res://scripts/models/skin_builder.gd")
const I := preload("res://scripts/models/insect_builder.gd")
const Alien := preload("res://scripts/models/alien_parts.gd")

## Metal palette (gunmetal, violet, bone) in faction_palettes.gd; tier
## finish (T1 dull, T2 polished, T3 chrome and runes) in tier_finish.gd.
const FP := preload("res://scripts/models/faction_palettes.gd")
const T := preload("res://scripts/models/tier_finish.gd")
const GOLD := Color(0.85, 0.63, 0.22)
const SHAPE_KEYS := ["pro", "abd", "abd_shape", "humps", "pattern", "legs", "leg_thick", "knee", "hair", "fang", "rake",
	"eyes", "spinnerets", "silk_trail", "tier", "veil", "crown", "stance", "sling", "role_sac", "tank"]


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
static func _add_sling(rig: Rig, team: Color) -> Node3D:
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


static func _leg_factors(spec: Dictionary) -> Array:
	var l: Variant = spec.get("legs", 1.0)
	if l is Array:
		return l
	return [float(l), float(l), float(l), float(l)]


static func _template(sp: Dictionary) -> Dictionary:
	var b := SkinB.new()
	var tier: int = sp.get("tier", 1)
	var ps: Vector3 = sp.get("pro", Vector3.ONE)
	var ar: Vector3 = sp.get("abd", Vector3(0.26, 0.22, 0.32))
	var shape: String = sp.get("abd_shape", "oval")
	var lf := _leg_factors(sp)
	var knee: float = sp.get("knee", 1.0)
	var hair: float = sp.get("hair", 1.0)
	var fs: float = sp.get("fang", 1.0)
	var hip_h: float = sp.get("stance", 0.22)
	var k := I.shape_key(sp, SHAPE_KEYS)
	var body := b.bone("Body", 0, Transform3D(Basis.IDENTITY, Vector3(0, hip_h, 0)))
	# Prosoma.
	b.add(body, I._cached("sp_pro|%s|%s" % [ps, shape], func() -> Mesh:
		var flat := 0.75 if shape == "flat" else 1.0
		return Kit.loft(PackedVector3Array([Vector3(0, 0.0, 0.17 * ps.z), Vector3(0, 0.01, 0.12 * ps.z), Vector3(0, 0.02, 0.04 * ps.z),
				Vector3(0, 0.03, -0.04 * ps.z), Vector3(0, 0.04 * ps.y, -0.11 * ps.z), Vector3(0, 0.035 * ps.y, -0.16 * ps.z), Vector3(0, 0.02, -0.19 * ps.z)]),
			PackedFloat32Array([0.04 * ps.x, 0.13 * ps.x, 0.17 * ps.x, 0.17 * ps.x, 0.14 * ps.x, 0.1 * ps.x, 0.04 * ps.x]),
			PackedFloat32Array([0.03, 0.065 * ps.y * flat, 0.08 * ps.y * flat, 0.085 * ps.y * flat, 0.085 * ps.y * flat, 0.07 * ps.y, 0.03]), 18, 4)),
			"body")
	b.add(body, I._cached("sp_sternum|%s" % ps, func() -> Mesh: return Kit.ellipsoid(Vector3(0.1 * ps.x, 0.035, 0.13 * ps.z), Callable(), 0.5, 8, 12)),
			"body", Transform3D(Basis.IDENTITY, Vector3(0, -0.045, 0.0)))
	if tier >= 2:
		b.add(body, I._cached("sp_carapace|%s" % ps, func() -> Mesh:
			var m := Kit.ellipsoid(Vector3(0.14 * ps.x, 0.04, 0.15 * ps.z), Callable(), 0.7, 12, 14)
			return Kit.paint_plate(m, func(p: Vector3) -> float: return 1.0 if p.y > -0.005 else 0.0)), "armor",
				Transform3D(Basis.IDENTITY, Vector3(0, 0.07 * ps.y, -0.02)))
		if tier >= 3:
			b.add(body, I._cached("sp_ctrim|%s" % ps, func() -> Mesh: return I._ring_mesh(0.14 * ps.x, 0.15 * ps.z, 0.012)), "trim",
					Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0.07 * ps.y, -0.02)))
	if hair >= 1.5:
		b.add(body, I._cached("sp_pro_hair|%s|%s" % [ps, hair], func() -> Mesh: return _fur(Vector3(0.15 * ps.x, 0.07 * ps.y, 0.17 * ps.z),
				int(30 * hair), 0.035, 11)), "bristle", Transform3D(Basis.IDENTITY, Vector3(0, 0.01, -0.01)))

	# Opisthosoma.
	var tilt := -0.22
	if shape == "tall":
		tilt = -0.75
	elif shape == "flat":
		tilt = -0.05
	var abd := b.bone("Abdomen", body, Transform3D(Basis(Vector3.RIGHT, tilt), Vector3(0, 0.03, 0.17 * ps.z)))
	var ac := Vector3(0, 0.05, ar.z * 0.95)
	var pattern: String = sp.get("pattern", "folium")
	b.add(abd, I._cached("sp_abd|%s|%s|%s|%s" % [ar, shape, pattern, sp.get("humps", false)], func() -> Mesh:
		var prof := func(t: float) -> float: return 1.0 - 0.25 * pow(1.0 - t, 2.0)
		match shape:
			"round":
				prof = func(t: float) -> float: return 1.0 - 0.08 * pow(1.0 - t, 2.0)
			"tall":
				prof = func(t: float) -> float: return (1.0 - 0.35 * pow(1.0 - t, 2.0)) * (0.92 + 0.08 * sin(t * PI * 3.0))
		var m := Kit.ellipsoid(ar, prof, 0.55, 20, 22)
		if sp.get("humps", false):
			var parts := [[m]]
			for sx in [-1.0, 1.0]:
				parts.append([Kit.ellipsoid(Vector3(ar.x * 0.25, ar.y * 0.3, ar.z * 0.22), Callable(), 0.7, 8, 10),
					Transform3D(Basis.IDENTITY, Vector3(sx * ar.x * 0.55, ar.y * 0.75, -ar.z * 0.45))])
			m = Kit.merge(parts)
		return Kit.paint_plate(m, func(p: Vector3) -> float: return _pattern(pattern, p, ar))), "abdomen", Transform3D(Basis.IDENTITY, ac))
	if pattern == "hourglass":
		# The widow's red hourglass, on the back where the camera sees it.
		b.add(abd, I._cached("sp_hourglass|%s" % ar, func() -> Mesh:
			var tri := func(sy: float) -> Array:
				return [Kit.ellipsoid(Vector3(ar.x * 0.22, 0.015, ar.z * 0.2), func(t: float) -> float: return t if sy > 0 else 1.0 - t, 1.0, 6, 8),
					Transform3D(Basis.IDENTITY, Vector3(0, 0, sy * ar.z * 0.18))]
			return Kit.merge([tri.call(1.0), tri.call(-1.0)])), "mark", Transform3D(Basis.IDENTITY, ac + Vector3(0, ar.y * 0.99, ar.z * 0.15)))
	elif pattern == "runes":
		b.add(abd, I._cached("sp_runes|%s" % ar, func() -> Mesh:
			var parts := []
			for i in 4:
				var z := lerpf(-0.5, 0.6, i / 3.0) * ar.z
				var y := ar.y * sqrt(maxf(1.0 - pow(z / ar.z, 2.0), 0.05)) * 0.99
				parts.append([I._ring_mesh(ar.x * (0.35 - i * 0.05), ar.z * 0.09, 0.012), Transform3D(Basis(Vector3.RIGHT, PI * 0.5 - z / ar.z * 0.9), Vector3(0, y, z))])
			return Kit.merge(parts)), "rune", Transform3D(Basis.IDENTITY, ac))
	if hair > 0.0:
		b.add(abd, I._cached("sp_abd_hair|%s|%s" % [ar, hair], func() -> Mesh: return _fur(ar * 0.97, int(60 * hair), 0.06, 3)), "bristle",
				Transform3D(Basis.IDENTITY, ac))
	var spin: float = sp.get("spinnerets", 1.0)
	b.add(abd, I._cached("sp_spin|%s" % spin, func() -> Mesh:
		var parts := []
		for sx in [-1.0, 0.0, 1.0]:
			parts.append([Kit.limb(0.05 * spin, 0.016 * spin, 0.01 * spin, 1.0, 6), Transform3D(Basis(Vector3.UP, -PI * 0.5 + sx * 0.35) * Basis(Vector3.BACK, -0.4),
					Vector3(sx * 0.02 * spin, -0.02, 0))])
		if sp.get("silk_trail", false):
			# A dragline of silk trailing from the spinnerets.
			var path := Kit.smooth_path(PackedVector3Array([Vector3(0, -0.02, 0.04), Vector3(0, -0.12, 0.2), Vector3(0, -0.2, 0.45)]),
					PackedFloat32Array([0.008, 0.006, 0.004]), 5)
			parts.append([Kit.tube(path[0], path[1], 4, 0.95)])
		return Kit.merge(parts)), "silk" if sp.get("silk_trail", false) else "body",
			Transform3D(Basis.IDENTITY, ac + Vector3(0, -ar.y * 0.25, ar.z * 0.92)))
	b.add(abd, I._cached("sp_pedicel", func() -> Mesh: return Kit.limb(0.08, 0.035, 0.04, 1.0, 8)), "body",
			Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(0, -0.01, -0.03)))

	# Head end.
	var head := b.bone("Head", body, Transform3D(Basis.IDENTITY, Vector3(0, 0.03 * ps.y, -0.15 * ps.z)))
	var eyes: Array = _eye_layout(str(sp.get("eyes", "wolf")))
	for e in eyes:
		for sx in [-1.0, 1.0]:
			b.add(head, I._cached("sp_eye_%s" % e[3], func() -> Mesh: return Kit.ellipsoid(Vector3.ONE * e[3], Callable(), 1.0, 8, 10)),
					"eye", Transform3D(Basis.IDENTITY, Vector3(sx * e[0] * ps.x, e[1] * ps.y, e[2])))
	if sp.get("crown", false):
		b.add(head, I._cached("sp_crown|%s" % ps, func() -> Mesh:
			var parts := []
			for i in 5:
				var a := lerpf(-1.1, 1.1, i / 4.0)
				var base := Vector3(sin(a) * 0.1 * ps.x, 0.07 * ps.y, cos(a) * 0.05 + 0.03)
				parts.append([Kit.tube(PackedVector3Array([base, base + Vector3(0, 0.08, 0.03), base + Vector3(0, 0.14, 0.07)]),
					PackedFloat32Array([0.018, 0.012, 0.002]), 6)])
			return Kit.merge(parts)), "trim")
	var fangs: Array[int] = []
	var palps: Array[int] = []
	var rake: bool = sp.get("rake", false)
	for sx in [-1.0, 1.0]:
		var piv := b.bone("Fang", head, Transform3D(Basis.IDENTITY, Vector3(sx * 0.038 * ps.x, -0.0, -0.05)))
		b.add(piv, I._cached("sp_chel|%s|%s|%s" % [fs, sx, rake], func() -> Mesh:
			var parts := [[Kit.ellipsoid(Vector3(0.036, 0.055, 0.04) * fs, func(t: float) -> float: return 0.75 + 0.25 * t, 0.6, 10, 10),
				Transform3D(Basis(Vector3.RIGHT, -0.35), Vector3(0, -0.035, -0.02) * fs)]]
			var path := Kit.smooth_path(PackedVector3Array([Vector3(0, -0.08, -0.035) * fs,
					Vector3(-sx * 0.015, -0.105, -0.045) * fs, Vector3(-sx * 0.04, -0.115, -0.02) * fs]),
					PackedFloat32Array([0.014 * fs, 0.01 * fs, 0.002]), 4)
			parts.append([Kit.tube(path[0], path[1], 7)])
			if rake:
				parts.append([Kit.bristles(PackedVector3Array([Vector3(sx * 0.015, -0.06, -0.06) * fs, Vector3(-sx * 0.005, -0.065, -0.062) * fs,
						Vector3(sx * 0.005, -0.07, -0.06) * fs]), PackedVector3Array([Vector3(0, 0.2, -1), Vector3(0, 0.1, -1), Vector3(0, 0, -1)]), 0.03 * fs, 0.006)])
			return Kit.merge(parts)), "dark")
		fangs.append(piv)
		var palp := b.bone("Palp", head, Transform3D(Basis.IDENTITY, Vector3(sx * 0.07 * ps.x, -0.025, -0.04)))
		var path := Kit.smooth_path(PackedVector3Array([Vector3.ZERO, Vector3(sx * 0.04, 0.05, -0.06),
				Vector3(sx * 0.055, 0.03, -0.13), Vector3(sx * 0.05, -0.05, -0.17)]), PackedFloat32Array([0.02, 0.019, 0.017, 0.019]), 3)
		b.add(palp, I._cached("sp_palp_%s" % sx, func() -> Mesh: return Kit.tube(path[0], path[1], 7)), "leg")
		palps.append(palp)

	# Legs.
	var yaws := [1.05, 0.38, -0.3, -0.95]
	var l1 := [0.4, 0.36, 0.33, 0.4]
	var l2 := [0.38, 0.33, 0.3, 0.37]
	var l3 := [0.3, 0.27, 0.25, 0.31]
	var thick: float = sp.get("leg_thick", 1.0)
	# Alien warriors: never fewer than two spine rows per leg.
	var spines := maxi(2, int(clampf(hair * 1.5, 0.0, 4.0)))
	var legs := []
	for pair in 4:
		for side_i in 2:
			var sx := 1.0 if side_i == 0 else -1.0
			var yaw: float = yaws[pair] if sx > 0.0 else PI - yaws[pair]
			var f: float = lf[pair]
			legs.append(I._build_leg(b, body, {"hip": Vector3(cos(yaw) * 0.1 * ps.x, -0.02, -sin(yaw) * 0.12 * ps.z), "yaw": yaw,
				"coxa": Vector2(0.05, 0.015 * knee), "l1": l1[pair] * f, "l2": l2[pair] * f, "l3": l3[pair] * f,
				"r": 0.022 * thick, "ta": lerpf(0.7, 1.25, clampf(knee - 0.5, 0.0, 1.0)), "reach": lerpf(0.68, 0.56, clampf(knee - 0.5, 0.0, 1.0)),
				"side": sx, "pair": pair, "offset": 0.0 if (pair + side_i) % 2 == 0 else 0.5, "spur": false, "spines": spines,
				"body_y": hip_h, "kind": "sp%s|%s|%s" % [thick, f, hair], "knee_cap": true}))
	Alien.spider(b, sp, body, head, abd, ps, ar, ac)
	var tmpl := b.commit()
	tmpl.rig = {"body": body, "head": head, "abdomen": abd, "mandibles": fangs, "antennae": palps, "funiculi": [], "legs": legs}
	tmpl.veil_at = Vector3(0, hip_h + 0.08 * ps.y, -0.12 * ps.z)
	return tmpl


## Team paint on the abdomen (0..1 weight at a point of the abdomen mesh).
static func _pattern(pattern: String, p: Vector3, ar: Vector3) -> float:
	var top := smoothstep(ar.y * 0.05, ar.y * 0.35, p.y)
	var u := p.z / ar.z * 0.5 + 0.5
	match pattern:
		"folium":
			var chev := fmod(u * 2.6 + absf(p.x) / ar.x * 1.1, 1.0)
			return top * smoothstep(0.0, 0.06, chev) * (1.0 - smoothstep(0.5, 0.58, chev)) * smoothstep(0.08, 0.2, u) * (1.0 - smoothstep(0.9, 0.98, u))
		"bands":
			return top * (1.0 - smoothstep(0.3, 0.4, absf(fmod(u * 4.0, 1.0) - 0.5) * 2.0))
		"hourglass", "runes":
			# Glossy black body: team only on a thin dorsal stripe.
			return top * (1.0 - smoothstep(0.08, 0.12, absf(p.x) / ar.x)) * smoothstep(0.15, 0.3, u)
	return 0.0


## [x, y, z, radius] per eye pair (mirrored).
static func _eye_layout(kind: String) -> Array:
	match kind:
		"jumper":
			return [[0.035, 0.03, -0.05, 0.034], [0.075, 0.035, -0.035, 0.015], [0.08, 0.06, 0.02, 0.016], [0.05, 0.07, 0.04, 0.01]]
		"cluster":
			return [[0.028, 0.035, -0.045, 0.028], [0.07, 0.03, -0.03, 0.02], [0.03, 0.065, -0.015, 0.02],
				[0.075, 0.055, 0.01, 0.02], [0.05, 0.085, 0.0, 0.016], [0.015, 0.09, 0.02, 0.014]]
		"tiny":
			return [[0.02, 0.03, -0.035, 0.012], [0.045, 0.03, -0.025, 0.01], [0.022, 0.045, -0.015, 0.009], [0.045, 0.045, 0.0, 0.009]]
	return [[0.028, 0.035, -0.045, 0.026], [0.07, 0.03, -0.03, 0.018], [0.03, 0.065, -0.015, 0.017], [0.075, 0.055, 0.01, 0.019]]


## Hair/fur bristles scattered over an ellipsoid surface.
static func _fur(radii: Vector3, count: int, length: float, seed: int) -> ArrayMesh:
	var roots := PackedVector3Array()
	var dirs := PackedVector3Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for i in count:
		var n := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.3, 1), rng.randf_range(-1, 1)).normalized()
		roots.append(n * radii)
		dirs.append((n + Vector3(0, 0.2, 0.6)).normalized())
	return Kit.bristles(roots, dirs, length, length * 0.09)
