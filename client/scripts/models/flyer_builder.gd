## Flying insect models (bees now, wasps next). Same conventions as the
## ground units: origin at the bottom of the body, forward -Z, nothing below
## y=0. Flight height and the ground shadow belong to the client (data
## unit.flight_height decides how high the root is raised), so the model only
## bobs a little upward from its origin.
extends RefCounted

const Kit := preload("res://scripts/models/mesh_kit.gd")
const Mat := preload("res://scripts/models/chitin_materials.gd")
const Rig := preload("res://scripts/models/insect_rig.gd")
const Insects := preload("res://scripts/models/insect_builder.gd")
const SkinB := preload("res://scripts/models/skin_builder.gd")

const BEE_YELLOW := Color(1.0, 0.6, 0.04)
const BEE_BLACK := Color(0.09, 0.07, 0.06)
const BEE_FUZZ := Color(0.62, 0.4, 0.12)
## Wing flap range: the fan covers bias +- amp so its edge matches the wing.
const FLAP_AMP := 0.85
const FLAP_BIAS := 0.35


static func bee(spec: Dictionary, team: Color) -> Node3D:
	var fighter: bool = spec.get("fighter", false)
	var queen: bool = spec.get("queen", false)
	var key := "bee|%s|%s" % [fighter, queen]
	var tmpl: Dictionary = Insects._templates.get(key, {})
	if tmpl.is_empty():
		tmpl = _bee_template(fighter, queen)
		Insects._templates[key] = tmpl
	var hair := {"fuzz": 0.85, "fuzz_color": Color(1.0, 0.82, 0.45), "roughness": 0.9, "clearcoat": 0.0,
		"mottling": 0.25, "mottle_scale": 90.0, "rim": 0.5, "rim_tint": 0.9, "pitting": 0.0, "skinned": true,
		"team_plate_mix": 0.85, "paint_gradient": 0.3}
	var mats := {
		"fuzz": Mat.chitin(BEE_FUZZ, team, 0.0, hair),
		"yellow": Mat.chitin(BEE_YELLOW, team, 0.0, {"fuzz": 0.45, "fuzz_color": Color(1.0, 0.85, 0.5),
			"roughness": 0.5, "clearcoat": 0.35, "clearcoat_roughness": 0.2, "mottling": 0.1, "mottle_scale": 40.0,
			"pitting": 0.1, "pit_scale": 90.0, "skinned": true, "translucency": 0.3}),
		"black": Mat.chitin(BEE_BLACK, team, 0.0, {"roughness": 0.35, "clearcoat": 0.8, "clearcoat_roughness": 0.1,
			"pitting": 0.3, "pit_scale": 90.0, "rim": 0.3, "skinned": true, "fuzz": 0.2, "fuzz_color": Color(0.6, 0.5, 0.4),
			"team_plate_mix": 0.85}),
		"eye": Insects._eye(team),
		"leg": Mat.chitin(BEE_BLACK, team, 0.0, {"roughness": 0.6, "clearcoat": 0.2, "fuzz": 0.6,
			"fuzz_color": Color(0.8, 0.65, 0.45), "pitting": 0.0, "skinned": true, "translucency": 0.2}),
		"pollen": Mat.matte(Color(1.0, 0.62, 0.12), {"roughness": 0.9, "mottling": 0.45, "mottle_scale": 120.0,
			"skinned": true, "rim": 0.4, "rim_tint": 0.9}),
	}
	var root: Node3D = Rig.new()
	root.name = String(spec.get("key", "Bee")).to_pascal_case()
	root.scale = Vector3.ONE * float(spec.get("scale", 1.0))
	var rig := root as Rig
	rig.mesh = SkinB.instance(tmpl, root, mats)
	rig.skeleton = rig.mesh.get_parent() as Skeleton3D
	rig.set_meta("template", tmpl)
	Insects.apply_rig(rig, tmpl.rig)
	rig.flying = true
	rig.flap_amp = FLAP_AMP
	rig.full_walk_speed = 1.2
	rig.melee_style = "sting"
	rig.ranged_style = "sting"
	rig.default_kind = "melee"
	rig.mandible_open = 0.3
	rig.attack_anim = str(spec.get("attack_anim", ""))
	rig.work_style = "bee"

	# Wings ride a bone attachment on the thorax so the vein shader keeps
	# its local coordinates; the rig flaps their pivots.
	var mount := BoneAttachment3D.new()
	mount.name = "WingMount"
	rig.skeleton.add_child(mount)
	mount.bone_name = "Body"
	var wing_m := Mat.wing(Color(0.85, 0.92, 1.0), 0.28)
	var fan_m := Mat.wing(Color(0.9, 0.95, 1.0), 0.08, 0.0, 0.25)
	var fw := 0.62 if queen else (0.55 if fighter else 0.48)
	for sx in [-1.0, 1.0]:
		var yaw := -0.45 if sx > 0.0 else PI + 0.45   # swept back
		for k in 2:
			var length: float = fw if k == 0 else fw * 0.68
			var width: float = length * (0.32 if k == 0 else 0.3)
			var wroot := Insects._node(mount, "WingRoot", Vector3(sx * 0.08, 0.13, -0.04 + k * 0.07))
			var pivot := Insects._node(wroot, "Wing", Vector3.ZERO)
			var w := Insects._part(pivot, Insects._mesh("bee_wing_%s_%s" % [length, width], func():
					return _wing_mesh(length, width)), wing_m, Vector3.ZERO)
			w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var fan := Insects._part(wroot, Insects._mesh("bee_fan_%s" % length, func():
					return _fan_mesh(length * 0.95, FLAP_BIAS - FLAP_AMP, FLAP_BIAS + FLAP_AMP)),
					fan_m, Vector3.ZERO)
			fan.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var wy := yaw + k * (-0.35 if sx > 0.0 else 0.35)
			# Hindwings beat slightly behind the forewings.
			rig.wings.append({"pivot": pivot, "yaw": wy, "bias": FLAP_BIAS, "lag": k * 0.6})
			fan.basis = Basis(Vector3.UP, wy)
	rig.finalize()
	root.set_meta("air", true)
	return root


## `queen`: the bee hero placeholder: long tapering abdomen, gold crown,
## bigger wings and a team sash.
static func _bee_template(fighter: bool, queen := false) -> Dictionary:
	# Body centre height that keeps the dangling legs at y >= 0.
	var lift := 0.42
	var b := SkinB.new()
	var body := b.bone("Body", 0, Transform3D(Basis.IDENTITY, Vector3(0, lift, 0)))
	# Thorax: round and densely hairy; scutum plate in team colour.
	b.add(body, Insects._cached("bee_thorax_%s" % fighter, func() -> Mesh:
		var m := Kit.ellipsoid(Vector3(0.17, 0.16, 0.18), Callable(), 0.55, 16, 18)
		return Kit.paint_plate(m, func(p: Vector3) -> float:
			return smoothstep(0.08 if fighter else 0.11, 0.14, p.y) * (1.0 - smoothstep(0.08, 0.13, absf(p.z))))), "fuzz")
	b.add(body, Insects._cached("bee_thorax_hair", func() -> Mesh:
		var roots := PackedVector3Array()
		var dirs := PackedVector3Array()
		var rng := RandomNumberGenerator.new()
		rng.seed = 21
		for i in 70:
			var n := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.6, 1), rng.randf_range(-1, 1)).normalized()
			roots.append(n * Vector3(0.17, 0.16, 0.18) * 0.96)
			dirs.append(n)
		return Kit.bristles(roots, dirs, 0.045, 0.006)), "fuzz")

	# Abdomen: tergite bands overlapping like plates, ending in the stinger.
	var abd := b.bone("Abdomen", body, Transform3D(Basis(Vector3.RIGHT, 0.35), Vector3(0, -0.01, 0.13)))
	var seg_f := [0.82, 1.0, 0.98, 0.85, 0.62] if not queen else [0.85, 1.05, 1.08, 1.02, 0.92, 0.75, 0.55]
	var seg_len := 0.25 if fighter else (0.24 if queen else 0.22)
	var z := 0.06
	for i in seg_f.size():
		var f: float = seg_f[i]
		var r := Vector3(0.2 * f, 0.18 * f, seg_len * 0.36)
		b.add(abd, Insects._cached("bee_seg_%s_%s" % [f, seg_len], func() -> Mesh: return Kit.ellipsoid(r,
				func(t: float) -> float: return 0.9 + 0.1 * t, 0.55, 12, 16)),
				"yellow" if i % 2 == 0 else "black", Transform3D(Basis.IDENTITY, Vector3(0, 0, z)))
		z += seg_len * 0.5
	var sting_len := 0.22 if fighter else 0.12
	b.add(abd, Insects._cached("bee_sting_%s" % sting_len, func() -> Mesh: return Kit.merge([
			[Kit.tube(PackedVector3Array([Vector3.ZERO, Vector3(0, -0.01, sting_len * 0.6), Vector3(0, -0.03, sting_len)]),
				PackedFloat32Array([0.03, 0.014, 0.002]), 8)],
			# Barbs along the lancet.
			[Kit.bristles(PackedVector3Array([Vector3(0, -0.012, sting_len * 0.55), Vector3(0, -0.018, sting_len * 0.7),
				Vector3(0, -0.024, sting_len * 0.85)]), PackedVector3Array([Vector3(0, 0.5, -1), Vector3(0, 0.5, -1),
				Vector3(0, 0.5, -1)]), 0.02, 0.004)]])), "black", Transform3D(Basis.IDENTITY, Vector3(0, -0.02, z - seg_len * 0.25)))

	# Head: big faceted compound eyes, three ocelli on the crown, elbowed
	# antennae, mandibles and the folded proboscis.
	var head := b.bone("Head", body, Transform3D(Basis.IDENTITY, Vector3(0, 0.02, -0.2)))
	b.add(head, Insects._cached("bee_head", func() -> Mesh: return Kit.ellipsoid(Vector3(0.14, 0.13, 0.09),
			func(t: float) -> float: return 0.85 + 0.15 * sin(t * PI), 0.55, 12, 16)), "black", Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.06)))
	if queen:
		b.add(head, Insects._cached("bee_crown", func() -> Mesh:
			var parts := []
			for i in 5:
				var a := lerpf(-1.0, 1.0, i / 4.0)
				var base := Vector3(sin(a) * 0.08, 0.1, -0.04 + cos(a) * 0.02)
				parts.append([Kit.tube(PackedVector3Array([base, base + Vector3(0, 0.07, 0.01), base + Vector3(0, 0.12, 0.02)]),
					PackedFloat32Array([0.016, 0.01, 0.002]), 6)])
			return Kit.merge(parts)), "pollen")
	var eye := Insects._cached("bee_eye", func() -> Mesh: return Kit.ellipsoid(Vector3(0.055, 0.1, 0.07), Callable(), 0.9, 12, 14))
	var mands: Array[int] = []
	var ants: Array[int] = []
	var funs: Array[int] = []
	for sx in [-1.0, 1.0]:
		b.add(head, eye, "eye", Transform3D(Basis(Vector3.UP, sx * 0.35), Vector3(sx * 0.11, 0.02, -0.07)))
		b.add(head, Insects._cached("bee_ocellus", func() -> Mesh: return Kit.ellipsoid(Vector3.ONE * 0.016, Callable(), 1.0, 6, 8)),
				"eye", Transform3D(Basis.IDENTITY, Vector3(sx * 0.035, 0.115, -0.04)))
		var scape := b.bone("Antenna", head, Transform3D(Basis.IDENTITY, Vector3(sx * 0.035, 0.06, -0.14)))
		var sdir := Vector3(sx * 0.25, 0.7, -0.4).normalized()
		b.add(scape, Insects._cached("bee_scape_%s" % sx, func() -> Mesh: return Kit.tube(
				PackedVector3Array([Vector3.ZERO, sdir * 0.1]), PackedFloat32Array([0.013, 0.012]), 6)), "black")
		var fun := b.bone("Funiculus", scape, Transform3D(Basis.IDENTITY, sdir * 0.1))
		b.add(fun, Insects._cached("bee_funic_%s" % sx, func() -> Mesh:
			var path := Kit.smooth_path(PackedVector3Array([Vector3.ZERO, Vector3(sx * 0.03, 0.02, -0.08),
					Vector3(sx * 0.06, -0.01, -0.16), Vector3(sx * 0.07, -0.04, -0.2)]),
					PackedFloat32Array([0.012, 0.011, 0.011, 0.013]), 3)
			return Kit.tube(path[0], path[1], 6)), "black")
		ants.append(scape)
		funs.append(fun)
		var mand := b.bone("Mandible", head, Transform3D(Basis.IDENTITY, Vector3(sx * 0.05, -0.08, -0.12)))
		b.add(mand, Insects._cached("bee_mand_%s_%s" % [sx, fighter], func() -> Mesh: return Insects._mandible(sx, 0.5, fighter)), "black")
		mands.append(mand)
	b.add(head, Insects._cached("bee_proboscis", func() -> Mesh:
		var path := Kit.smooth_path(PackedVector3Array([Vector3(0, -0.09, -0.1), Vector3(0, -0.13, -0.06),
				Vector3(0, -0.14, 0.03), Vector3(0, -0.12, 0.1)]), PackedFloat32Array([0.018, 0.014, 0.01, 0.006]), 3)
		return Kit.tube(path[0], path[1], 6)), "black")

	# Six legs, hairy; workers carry pollen baskets on the hind tibiae.
	var yaws := [0.5, 0.0, -0.5]
	var legs := []
	for pair in 3:
		for side_i in 2:
			var sx := 1.0 if side_i == 0 else -1.0
			var l := 0.15 + pair * 0.02
			var s := {"hip": Vector3(sx * 0.1, -0.1, -0.06 + pair * 0.06), "yaw": yaws[pair] if sx > 0.0 else PI - yaws[pair],
				"coxa": Vector2(0.03, -0.02), "l1": l, "l2": l * 1.05, "l3": l * 0.8, "r": 0.016, "ta": 0.5,
				"reach": 0.6, "side": sx, "pair": pair, "offset": 0.0, "spur": pair == 2, "spines": 1,
				"body_y": lift, "kind": "bee"}
			var leg := Insects._build_leg(b, body, s)
			if pair == 2 and not fighter:
				b.add(leg.tibia, Insects._cached("bee_pollen", func() -> Mesh: return Kit.ellipsoid(Vector3(0.05, 0.045, 0.045),
						Callable(), 0.7, 10, 12)), "pollen", Transform3D(Basis.IDENTITY, Vector3(l * 0.7, 0, 0)))
			legs.append(leg)
	var tmpl := b.commit()
	tmpl.rig = {"body": body, "head": head, "abdomen": abd, "mandibles": mands, "antennae": ants,
		"funiculi": funs, "legs": legs}
	return tmpl


## Flat teardrop wing in the XZ plane along +X. COLOR.g marks the outline so
## the shader can darken the edge vein.
static func _wing_mesh(length: float, width: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var outline := PackedVector3Array()
	var n := 16
	for i in n + 1:   # leading edge (-Z), root to tip
		var t := float(i) / n
		outline.append(Vector3(t * length, 0, -width * 0.7 * pow(sin(t * PI), 0.7) * (0.6 + 0.4 * t)))
	for i in range(n - 1, 0, -1):   # trailing edge (+Z), tip back to root
		var t := float(i) / n
		outline.append(Vector3(t * length, 0, width * pow(sin(t * PI), 0.6) * (0.5 + 0.5 * t)))
	var c := Vector3(length * 0.5, 0, 0)
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		# Front face up, matching the normal (the shader draws both sides and
		# flips normals for back faces, so a mismatch darkens the top).
		for v: Vector3 in [c, a, b]:
			st.set_normal(Vector3.UP)
			st.set_color(Color(1, 0 if v == c else 1, 1))
			st.add_vertex(v)
	return st.commit()


## Annular sector in the XY plane between angles a0..a1 (rotation about Z),
## the area swept by the wingtip: drawn faintly it reads as motion blur.
static func _fan_mesh(radius: float, a0: float, a1: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 12
	var inner := radius * 0.15
	for i in n:
		var t0 := lerpf(a0, a1, float(i) / n)
		var t1 := lerpf(a0, a1, float(i + 1) / n)
		var p := [Vector3(cos(t0), sin(t0), 0) * inner, Vector3(cos(t1), sin(t1), 0) * inner,
			Vector3(cos(t1), sin(t1), 0) * radius, Vector3(cos(t0), sin(t0), 0) * radius]
		for k in [0, 1, 2, 0, 2, 3]:   # front face along the BACK normal
			st.set_normal(Vector3.BACK)
			st.set_color(Color(1, 0, 1))
			st.add_vertex(p[k])
	return st.commit()
