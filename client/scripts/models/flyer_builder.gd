## Flying insect models (bees now, wasps next). Same conventions as the
## ground insects (origin on the ground, forward -Z) but the body hovers at
## `hover` above the origin and a blob shadow marks the ground position, so
## selection circles and health bars still anchor to the footprint.
extends RefCounted

const Kit := preload("res://scripts/models/mesh_kit.gd")
const Mat := preload("res://scripts/models/chitin_materials.gd")
const Rig := preload("res://scripts/models/insect_rig.gd")
const Insects := preload("res://scripts/models/insect_builder.gd")
const ShadowBlob := preload("res://scripts/models/shadow_blob.gd")

const BEE_YELLOW := Color(1.0, 0.6, 0.04)
const BEE_BLACK := Color(0.09, 0.07, 0.06)
const BEE_FUZZ := Color(0.85, 0.55, 0.15)
## Wing flap range: the fan covers bias +- amp so its edge matches the wing.
const FLAP_AMP := 0.85
const FLAP_BIAS := 0.35


static func bee(spec: Dictionary, team: Color) -> Node3D:
	var fighter: bool = spec.get("fighter", false)
	var hover: float = spec.get("hover", 1.5)
	var root: Node3D = Rig.new()
	root.name = String(spec.get("key", "Bee")).to_pascal_case()
	root.scale = Vector3.ONE * float(spec.get("scale", 1.0))
	var rig := root as Rig
	rig.flying = true
	rig.flap_amp = FLAP_AMP
	rig.full_walk_speed = 1.2

	var fuzz_m := Mat.matte(BEE_FUZZ, {"mottling": 0.2, "mottle_scale": 60.0, "rim": 0.7,
			"rim_tint": 0.8, "roughness": 0.95})
	var black_m := Mat.chitin(BEE_BLACK, team, 0.0, {"roughness": 0.35, "mottling": 0.05})
	var yellow_m := Mat.chitin(BEE_YELLOW, team, 0.0, {"roughness": 0.45, "clearcoat": 0.3,
			"mottling": 0.12, "mottle_scale": 30.0, "rim": 0.4, "rim_tint": 0.9})
	var team_m := Mat.chitin(BEE_BLACK, team, 0.9, {"rim": 0.6, "roughness": 0.3})
	var eye_m := Mat.chitin(Color(0.05, 0.04, 0.06), team, 0.0, {"roughness": 0.06, "clearcoat": 1.0,
			"rim": 0.9, "rim_tint": 0.2, "specular": 1.0, "mottling": 0.0})

	var shadow := ShadowBlob.make(0.45, 0.5)
	root.add_child(shadow)
	rig.shadow = shadow

	var body := Insects._node(root, "Body", Vector3(0, hover, 0))
	rig.body = body
	# Fuzzy round thorax with a team-coloured collar behind the head.
	Insects._part(body, Insects._mesh("bee_thorax", func(): return Kit.ellipsoid(
			Vector3(0.17, 0.16, 0.18))), fuzz_m, Vector3.ZERO)
	var collar := Insects._part(body, Insects._mesh("bee_collar", func(): return Insects._ring_mesh(
			0.12, 0.11, 0.022)), team_m, Vector3(0, 0.0, -0.15))
	collar.basis = Basis(Vector3.RIGHT, 0.2)
	if fighter:
		Insects._part(body, Insects._mesh("bee_armor", func(): return Kit.ellipsoid(
				Vector3(0.13, 0.06, 0.15))), team_m, Vector3(0, 0.13, 0.0))

	# Segmented abdomen: overlapping ring segments alternating yellow/black,
	# tapering to the stinger. Real geometry, so the stripes catch light.
	var abd := Insects._node(body, "Abdomen", Vector3(0, -0.01, 0.13))
	abd.basis = Basis(Vector3.RIGHT, 0.35)
	rig.abdomen = abd
	var seg_f := [0.82, 1.0, 0.98, 0.85, 0.62]
	var seg_len := 0.25 if fighter else 0.22
	var z := 0.06
	for i in seg_f.size():
		var f: float = seg_f[i]
		var r := Vector3(0.2 * f, 0.18 * f, seg_len * 0.36)
		var mat: Material = yellow_m if i % 2 == 0 else black_m
		Insects._part(abd, Insects._mesh("bee_seg_%s_%s" % [f, seg_len], func(): return Kit.ellipsoid(r)),
				mat, Vector3(0, 0, z))
		z += seg_len * 0.5
	var sting_len := 0.22 if fighter else 0.12
	Insects._part(abd, Insects._mesh("bee_sting_%s" % sting_len, func(): return Kit.tube(
			PackedVector3Array([Vector3.ZERO, Vector3(0, -0.01, sting_len * 0.6), Vector3(0, -0.03, sting_len)]),
			PackedFloat32Array([0.035, 0.016, 0.002]), 8)), black_m, Vector3(0, -0.02, z - seg_len * 0.25))

	# Head with big compound eyes.
	var head := Insects._node(body, "Head", Vector3(0, 0.02, -0.2))
	rig.head = head
	Insects._part(head, Insects._mesh("bee_head", func(): return Kit.ellipsoid(
			Vector3(0.14, 0.13, 0.1))), black_m, Vector3(0, 0, -0.06))
	for sx in [-1.0, 1.0]:
		var eye := Insects._part(head, Insects._mesh("bee_eye", func(): return Kit.ellipsoid(
				Vector3(0.06, 0.1, 0.075))), eye_m, Vector3(sx * 0.11, 0.02, -0.07))
		eye.basis = Basis(Vector3.UP, sx * 0.35)
		var piv := Insects._node(head, "Antenna", Vector3(sx * 0.04, 0.07, -0.14))
		var path := Kit.smooth_path(PackedVector3Array([Vector3.ZERO, Vector3(sx * 0.03, 0.1, -0.02),
				Vector3(sx * 0.07, 0.13, -0.12), Vector3(sx * 0.09, 0.1, -0.2)]),
				PackedFloat32Array([0.016, 0.014, 0.013, 0.02]), 3)
		Insects._part(piv, Insects._mesh("bee_ant_%s" % sx, func(): return Kit.tube(path[0], path[1], 6)),
				black_m, Vector3.ZERO)
		rig.antennae.append(piv)
		var mand := Insects._node(head, "Mandible", Vector3(sx * 0.05, -0.08, -0.12))
		Insects._part(mand, Insects._mesh("bee_mand_%s" % sx, func(): return Insects._mandible(sx, 0.5,
				fighter)), black_m, Vector3.ZERO)
		rig.mandibles.append(mand)

	# Six short legs hanging under the thorax.
	var yaws := [0.5, 0.0, -0.5]
	for pair in 3:
		for side_i in 2:
			var sx := 1.0 if side_i == 0 else -1.0
			var mesh := Insects._mesh("bee_leg_%d" % pair, func(): return Insects._leg(
					0.45 + pair * 0.06, 0.12, 0.7, 0.06, false))
			Insects._add_leg(rig, body, Vector3(sx * 0.1, -0.1, -0.06 + pair * 0.06), mesh, black_m,
					yaws[pair], sx, pair)

	# Four wings: big forewing and smaller hindwing per side, on a static
	# wing root that also carries the blur fan.
	var wing_m := Mat.wing(Color(0.85, 0.92, 1.0), 0.28)
	var fan_m := Mat.wing(Color(0.9, 0.95, 1.0), 0.08, 0.0, 0.25)
	var fw := 0.55 if fighter else 0.48
	for sx in [-1.0, 1.0]:
		var yaw := -0.45 if sx > 0.0 else PI + 0.45   # swept back
		for k in 2:
			var length: float = fw if k == 0 else fw * 0.68
			var width: float = length * (0.32 if k == 0 else 0.3)
			var wroot := Insects._node(body, "WingRoot", Vector3(sx * 0.08, 0.13, -0.04 + k * 0.07))
			var pivot := Insects._node(wroot, "Wing", Vector3.ZERO)
			var w := Insects._part(pivot, Insects._mesh("bee_wing_%s_%s" % [length, width], func():
					return _wing_mesh(length, width)), wing_m, Vector3.ZERO)
			w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var fan := Insects._part(wroot, Insects._mesh("bee_fan_%s" % length, func():
					return _fan_mesh(length * 0.95, FLAP_BIAS - FLAP_AMP, FLAP_BIAS + FLAP_AMP)),
					fan_m, Vector3.ZERO)
			fan.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# Hindwings beat slightly behind the forewings.
			rig.wings.append({"pivot": pivot, "yaw": yaw + k * (-0.35 if sx > 0.0 else 0.35),
				"bias": FLAP_BIAS, "lag": k * 0.6})
			fan.basis = Basis(Vector3.UP, yaw + k * (-0.35 if sx > 0.0 else 0.35))
	rig.finalize()
	root.set_meta("air", true)
	return root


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
		for v: Vector3 in [c, b, a]:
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
		for k in [0, 2, 1, 0, 3, 2]:
			st.set_normal(Vector3.BACK)
			st.set_color(Color(1, 0, 1))
			st.add_vertex(p[k])
	return st.commit()
