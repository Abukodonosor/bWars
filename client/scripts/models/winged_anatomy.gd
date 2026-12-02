## Generic flying insect body plan (lacewings, wasps, flies, moths and the
## bee faction's extra castes): head with big compound eyes, a thorax that
## carries 1-2 wing pairs and six dangling legs, a segmented abdomen. The
## rig flies it (insect_rig flight pose: hover bob, banking, wing flap).
## The body hovers above the origin, which stays on the ground (the client
## lifts the whole model by the data flight_height).
##
## SPEC keys: thorax (Vector3 radii), abdomen (Vector3: rx, ry, length),
## abd_segs, head (Vector3 radii), eye (radius factor), wing (length),
## wing_w (width factor), hind (hindwing length factor, 0 = one pair),
## roof (wing tilt up at rest), antenna (length), sting (length),
## colors {body, abdomen, dark, leg, band}, wing_tint, eye_glow (Color),
## tier, horns, scale, attack_anim, plates (abdomen team plates).
extends RefCounted

const Kit := preload("res://scripts/models/mesh_kit.gd")
const Mat := preload("res://scripts/models/chitin_materials.gd")
const Rig := preload("res://scripts/models/insect_rig.gd")
const SkinB := preload("res://scripts/models/skin_builder.gd")
const I := preload("res://scripts/models/insect_builder.gd")
const F := preload("res://scripts/models/flyer_builder.gd")

const GOLD := Color(0.85, 0.63, 0.22)


static func build(spec: Dictionary, team: Color, deco := Callable()) -> Node3D:
	var key := "wing|%s" % spec.get("key", "")
	var tmpl: Dictionary = I._templates.get(key, {})
	if tmpl.is_empty():
		tmpl = _template(spec, deco)
		I._templates[key] = tmpl
	var cols := {"body": Color(0.35, 0.6, 0.25), "abdomen": Color(0.4, 0.65, 0.3), "dark": Color(0.06, 0.05, 0.04),
		"leg": Color(0.45, 0.6, 0.3), "band": Color(0.1, 0.12, 0.05)}
	cols.merge(spec.get("colors", {}), true)
	var eye_glow: Color = spec.get("eye_glow", Color(1.0, 0.75, 0.2))
	var mats := {
		"body": I._chitin(cols.body, team, {"clearcoat": 0.9, "roughness": 0.3, "translucency": 0.35, "pitting": 0.15}),
		"abdomen": I._chitin(cols.abdomen, team, {"clearcoat": 0.9, "roughness": 0.3, "translucency": 0.5, "pitting": 0.1,
			"band_freq": float(spec.get("band_freq", 0.0)), "band_axis": Vector3(0, 0, 1), "band_strength": 0.8,
			"band_color": cols.band}),
		"dark": I._chitin(cols.dark, team, {"roughness": 0.2, "clearcoat": 1.0, "pitting": 0.2}),
		"leg": I._chitin(cols.leg, team, {"translucency": 0.4, "pitting": 0.0}),
		"eye": Mat.glow(eye_glow, 0.9, {"skinned": true, "base_color": eye_glow.darkened(0.4), "facets": 0.8,
			"facet_scale": 150.0, "clearcoat": 1.0, "roughness": 0.08, "specular": 1.0}),
		"armor": I._chitin(cols.dark.lerp(cols.body, 0.3), team, {"team_plate_mix": 0.85, "clearcoat": 1.0, "roughness": 0.2,
			"specular": 0.8}),
		"trim": I._chitin(GOLD, team, {"roughness": 0.2, "clearcoat": 1.0, "specular": 0.9, "team_plate_mix": 0.0}),
		"glow": Mat.glow(spec.get("glow", eye_glow), 1.6, {"skinned": true}),
		"sac": Mat.glow(spec.get("glow", eye_glow), 0.8, {"skinned": true, "base_color": Color(0.5, 0.4, 0.1), "translucency": 0.9,
			"roughness": 0.1, "clearcoat": 1.0, "fresnel_glow": 1.4}),
	}
	var root: Node3D = Rig.new()
	root.name = String(spec.get("key", "Flyer")).to_pascal_case()
	root.scale = Vector3.ONE * float(spec.get("scale", 1.0))
	var rig := root as Rig
	rig.mesh = SkinB.instance(tmpl, root, mats)
	rig.skeleton = rig.mesh.get_parent() as Skeleton3D
	rig.set_meta("template", tmpl)
	I.apply_rig(rig, tmpl.rig)
	rig.flying = true
	rig.flap_hz = float(spec.get("flap_hz", 14.0))
	rig.flap_amp = float(spec.get("flap_amp", 0.7))
	rig.hover_bob = 0.05
	rig.full_walk_speed = 1.2
	rig.melee_style = "sting"
	rig.ranged_style = "spray"
	rig.default_kind = "ranged" if spec.get("ranged", false) else "melee"
	rig.attack_anim = str(spec.get("attack_anim", ""))
	rig.work_style = str(spec.get("work_style", "bee"))
	# Wings on a bone attachment (vein shader needs unskinned positions).
	var mount := BoneAttachment3D.new()
	mount.name = "WingMount"
	rig.skeleton.add_child(mount)
	mount.bone_name = "Body"
	var wl: float = spec.get("wing", 0.5)
	var ww: float = spec.get("wing_w", 0.3)
	var hind: float = spec.get("hind", 0.9)
	var roof: float = spec.get("roof", 0.35)
	var thx: Vector3 = spec.get("thorax", Vector3(0.1, 0.09, 0.13))
	var wing_m := Mat.wing(spec.get("wing_tint", Color(0.8, 1.0, 0.85)), float(spec.get("wing_alpha", 0.3)), float(spec.get("veins", 0.9)))
	var fan_m := Mat.wing(Color(0.9, 0.95, 1.0), 0.07, 0.0, 0.25)
	for sx in [-1.0, 1.0]:
		var yaw := -0.25 if sx > 0.0 else PI + 0.25
		for k in (2 if hind > 0.0 else 1):
			var length: float = wl * (1.0 if k == 0 else hind)
			var width: float = length * ww
			var wroot := I._node(mount, "WingRoot", Vector3(sx * thx.x * 0.6, thx.y * 0.75, -thx.z * 0.25 + k * thx.z * 0.5))
			var pivot := I._node(wroot, "Wing", Vector3.ZERO)
			var w := I._part(pivot, I._mesh("xwing_%s_%s" % [length, width], func(): return F._wing_mesh(length, width)), wing_m, Vector3.ZERO)
			w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var fan := I._part(wroot, I._mesh("xfan_%s" % length, func(): return F._fan_mesh(length * 0.95, roof - 0.7, roof + 0.7)),
					fan_m, Vector3.ZERO)
			fan.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var wy := yaw + k * (-0.3 if sx > 0.0 else 0.3)
			rig.wings.append({"pivot": pivot, "yaw": wy, "bias": roof, "lag": k * 0.8})
			fan.basis = Basis(Vector3.UP, wy)
	rig.finalize()
	root.set_meta("air", true)
	return root


static func _template(sp: Dictionary, deco: Callable) -> Dictionary:
	var thx: Vector3 = sp.get("thorax", Vector3(0.1, 0.09, 0.13))
	var ab: Vector3 = sp.get("abdomen", Vector3(0.07, 0.065, 0.5))
	var hr: Vector3 = sp.get("head", Vector3(0.08, 0.07, 0.07))
	var tier: int = sp.get("tier", 1)
	var leg_l: float = sp.get("leg_len", 0.16)
	var lift := leg_l * 1.25 + thx.y * 0.6
	var b := SkinB.new()
	var body := b.bone("Body", 0, Transform3D(Basis.IDENTITY, Vector3(0, lift, 0)))
	var thor := Kit.ellipsoid(thx, func(t: float) -> float: return 0.85 + 0.15 * sin(t * PI), 0.55, 12, 14)
	thor = Kit.paint_plate(thor, func(p: Vector3) -> float: return smoothstep(thx.y * 0.55, thx.y * 0.85, p.y))
	b.add(body, thor, "body")
	if tier >= 2:
		b.add(body, Kit.ellipsoid(Vector3(thx.x * 0.8, thx.y * 0.3, thx.z * 0.7), Callable(), 0.6, 8, 10), "armor",
				Transform3D(Basis.IDENTITY, Vector3(0, thx.y * 0.75, 0)))
	# Abdomen: tapering segments, slightly drooping.
	var abd := b.bone("Abdomen", body, Transform3D(Basis(Vector3.RIGHT, -0.12), Vector3(0, -thx.y * 0.1, thx.z * 0.85)))
	var n: int = sp.get("abd_segs", 6)
	var z := 0.0
	var seg := ab.z / n
	for k in n:
		var f := sin(lerpf(0.25, 1.0, float(k) / n) * PI * 0.9 + 0.2)
		var m := Kit.ellipsoid(Vector3(ab.x * f, ab.y * f, seg * 0.62), Callable(), 0.55, 8, 12)
		if sp.get("plates", false) and k % 2 == 0:
			m = Kit.paint_plate(m, func(p: Vector3) -> float: return smoothstep(ab.y * f * 0.4, ab.y * f * 0.8, p.y))
		b.add(abd, m, "abdomen", Transform3D(Basis.IDENTITY, Vector3(0, 0, z + seg * 0.5)))
		z += seg
	var sting: float = sp.get("sting", 0.0)
	if sting > 0.0:
		b.add(abd, Kit.tube(PackedVector3Array([Vector3(0, 0, z), Vector3(0, -0.01, z + sting * 0.6), Vector3(0, -0.03, z + sting)]),
				PackedFloat32Array([ab.x * 0.35, ab.x * 0.15, 0.002]), 7), "dark")
	# Head and its big eyes.
	var head := b.bone("Head", body, Transform3D(Basis.IDENTITY, Vector3(0, thx.y * 0.1, -thx.z * 0.9)))
	b.add(head, Kit.ellipsoid(hr, Callable(), 0.55, 10, 12), "body", Transform3D(Basis.IDENTITY, Vector3(0, 0, -hr.z * 0.7)))
	var er: float = sp.get("eye", 0.55)
	var mands: Array[int] = []
	var ants: Array[int] = []
	for sx in [-1.0, 1.0]:
		b.add(head, Kit.ellipsoid(Vector3(hr.x * er * 0.8, hr.y * er, hr.z * er), Callable(), 0.9, 10, 12), "eye",
				Transform3D(Basis.IDENTITY, Vector3(sx * hr.x * 0.75, hr.y * 0.15, -hr.z * 0.85)))
		var a := b.bone("Antenna", head, Transform3D(Basis.IDENTITY, Vector3(sx * hr.x * 0.3, hr.y * 0.5, -hr.z * 1.4)))
		var al: float = sp.get("antenna", 0.35)
		var path := Kit.smooth_path(PackedVector3Array([Vector3.ZERO, Vector3(sx * al * 0.25, al * 0.25, -al * 0.45),
				Vector3(sx * al * 0.45, al * 0.2, -al)]), PackedFloat32Array([0.008, 0.006, 0.004]), 4)
		b.add(a, Kit.tube(path[0], path[1], 5), "dark")
		ants.append(a)
		var m := b.bone("Mandible", head, Transform3D(Basis.IDENTITY, Vector3(sx * hr.x * 0.35, -hr.y * 0.5, -hr.z * 1.3)))
		b.add(m, I._mandible(sx, float(sp.get("jaws", 0.5)), tier >= 2), "dark")
		mands.append(m)
	var horns: int = sp.get("horns", 0)
	for k in horns:
		var a := lerpf(-0.9, 0.9, float(k) / maxf(horns - 1, 1))
		var base := Vector3(sin(a) * hr.x * 0.6, hr.y * 0.7, -hr.z * 0.6)
		b.add(head, Kit.tube(PackedVector3Array([base, base + Vector3(sin(a) * 0.03, hr.y * 0.8, 0.02), base + Vector3(sin(a) * 0.05, hr.y * 1.4, 0.07)]),
				PackedFloat32Array([hr.x * 0.12, hr.x * 0.07, 0.003]), 6), "trim" if tier >= 3 else "dark")
	# Six legs (they dangle in flight).
	var legs := []
	var yaws := [0.5, 0.0, -0.5]
	for pair in 3:
		for side_i in 2:
			var sx := 1.0 if side_i == 0 else -1.0
			var l := leg_l * (0.9 + pair * 0.1)
			var s := {"hip": Vector3(sx * thx.x * 0.55, -thx.y * 0.6, -thx.z * 0.4 + pair * thx.z * 0.4),
				"yaw": yaws[pair] if sx > 0.0 else PI - yaws[pair], "coxa": Vector2(0.02, -0.015),
				"l1": l * 0.45, "l2": l * 0.5, "l3": l * 0.35, "r": 0.012, "ta": 0.5, "reach": 0.6, "side": sx, "pair": pair,
				"offset": 0.0, "spur": false, "spines": 0, "body_y": lift, "kind": "wing%s" % l}
			legs.append(I._build_leg(b, body, s))
	if deco.is_valid():
		deco.call(b, {"body": body, "head": head, "abdomen": abd, "thorax": thx, "abd": ab, "head_r": hr}, sp)
	var tmpl := b.commit()
	tmpl.rig = {"body": body, "head": head, "abdomen": abd, "mandibles": mands, "antennae": ants, "funiculi": [], "legs": legs}
	return tmpl
