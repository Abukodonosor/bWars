## Builds the ant and spider unit models from small spec dictionaries.
##
## Layout conventions (model space, before the root's scale): origin on the
## ground under the body centre, forward is -Z, a worker ant is ~1.2 long so
## it fits the sim's default unit radius of 0.5. Meshes are cached by key, so a
## hundred workers share one set of meshes and (per team) one set of materials.
extends RefCounted

const Kit := preload("res://scripts/models/mesh_kit.gd")
const Mat := preload("res://scripts/models/chitin_materials.gd")
const Rig := preload("res://scripts/models/insect_rig.gd")

static var _meshes: Dictionary = {}

## Species palettes: body identity colour. Team colour goes on accents only, so
## a red player's yellow ants still read as yellow ants.
const ANT_PALETTES := {
	"": {"body": Color(0.16, 0.11, 0.09), "head": Color(0.13, 0.09, 0.08),
		"gaster": Color(0.14, 0.10, 0.08), "leg": Color(0.11, 0.08, 0.07)},
	"red_ants": {"body": Color(0.66, 0.17, 0.08), "head": Color(0.52, 0.12, 0.06),
		"gaster": Color(0.40, 0.09, 0.05), "leg": Color(0.42, 0.11, 0.06)},
	"yellow_ants": {"body": Color(0.88, 0.60, 0.16), "head": Color(0.80, 0.50, 0.12),
		"gaster": Color(0.92, 0.66, 0.20), "leg": Color(0.60, 0.38, 0.10)},
}
const SPIDER_PALETTE := {
	"body": Color(0.22, 0.16, 0.26), "abdomen": Color(0.25, 0.17, 0.30),
	"leg": Color(0.17, 0.13, 0.20), "fang": Color(0.10, 0.07, 0.09),
}
const EYE_DARK := Color(0.03, 0.03, 0.04)


static func ant(spec: Dictionary, team: Color) -> Node3D:
	var pal: Dictionary = ANT_PALETTES.get(spec.get("species", ""), ANT_PALETTES[""])
	var soldier: bool = spec.get("soldier", false)
	var key: String = spec.get("key", "ant")
	var hip_h := 0.30
	var root := _root(spec)
	var rig := root as Rig

	var body_m := Mat.chitin(pal.body, team, 0.0, {"mottling": 0.1, "mottle_scale": 14.0})
	var head_m := Mat.chitin(pal.head, team, 0.0, {"mottling": 0.1, "mottle_scale": 14.0})
	var leg_m := Mat.chitin(pal.leg, team, 0.0, {"rim": 0.45})
	var gaster_m := Mat.chitin(pal.gaster, team, 0.0,
			{"band_freq": 7.0, "band_strength": 0.3, "clearcoat": 0.9, "roughness": 0.25})
	var team_m := Mat.chitin(pal.body, team, 0.9, {"rim": 0.6, "roughness": 0.3})

	var body := _node(root, "Body", Vector3(0, hip_h, 0))
	rig.body = body
	# Mesosoma: a raised pronotum hump in front of a narrower rear thorax.
	var tw := 0.15 if soldier else 0.12
	_part(body, _mesh("ant_thorax_%s" % tw, func(): return Kit.ellipsoid(Vector3(tw, tw * 0.9, 0.19))),
			body_m, Vector3(0, 0, 0.02))
	_part(body, _mesh("ant_pronotum_%s" % tw, func(): return Kit.ellipsoid(Vector3(tw * 1.15, tw, tw)))
			, body_m, Vector3(0, 0.05, -0.1))
	# Petiole node between thorax and gaster: a key ant silhouette cue.
	_part(body, _mesh("ant_petiole", func(): return Kit.ellipsoid(Vector3(0.05, 0.08, 0.05))),
			body_m, Vector3(0, 0.04, 0.22))

	# Gaster, tilted down at the back like a real ant.
	var gr: Vector3 = spec.get("gaster", Vector3(0.24, 0.21, 0.30))
	var abd := _node(body, "Abdomen", Vector3(0, 0.03, 0.25))
	abd.basis = Basis(Vector3.RIGHT, 0.22)
	rig.abdomen = abd
	var gaster_mesh := _mesh("ant_gaster_%s" % gr, func(): return Kit.ellipsoid(gr,
			func(t: float) -> float: return 1.0 - 0.25 * pow(1.0 - t, 3.0)))
	var gaster_glow: Variant = spec.get("gaster_glow")
	if gaster_glow != null:
		gaster_m = Mat.glow(gaster_glow, 0.6, {"base_color": pal.gaster.lerp(gaster_glow, 0.5),
				"band_freq": 7.0, "band_strength": 0.35, "fresnel_glow": 2.0})
	_part(abd, gaster_mesh, gaster_m, Vector3(0, 0.02, gr.z * 0.95))
	# Team band around the widest part of the gaster.
	_part(abd, _mesh("ant_band_%s" % gr, func(): return _ring_mesh(gr.x * 0.99, gr.y * 0.99, 0.035)),
			team_m, Vector3(0, 0.02, gr.z * 0.8))

	# Head.
	var hr: Vector3 = spec.get("head", Vector3(0.19, 0.16, 0.17))
	var head := _node(body, "Head", Vector3(0, 0.08, -0.2))
	head.basis = Basis(Vector3.RIGHT, 0.25)  # head pitched down, mandibles forward
	rig.head = head
	var head_center := Vector3(0, 0.0, -hr.z * 0.85)
	_part(head, _mesh("ant_head_%s" % hr, func(): return Kit.ellipsoid(hr,
			func(t: float) -> float: return 0.8 + 0.2 * sin(t * PI) + 0.08 * (1.0 - t))), head_m, head_center)
	var eye_m := Mat.chitin(EYE_DARK, team, 0.0, {"roughness": 0.08, "clearcoat": 1.0, "rim": 0.9,
			"rim_tint": 0.1, "mottling": 0.0, "specular": 1.0})
	for sx in [-1.0, 1.0]:
		var eye := _part(head, _mesh("ant_eye", func(): return Kit.ellipsoid(Vector3(0.05, 0.06, 0.06))),
				eye_m, head_center + Vector3(sx * hr.x * 0.85, hr.y * 0.25, -hr.z * 0.15))
		eye.basis = Basis(Vector3.UP, sx * 0.3)
	if soldier:
		# Team-coloured crest plate: reads the owner from far away.
		var crest := _part(head, _mesh("ant_crest_%s" % hr, func(): return Kit.ellipsoid(
				Vector3(hr.x * 0.28, hr.y * 0.4, hr.z * 0.85))), team_m,
				head_center + Vector3(0, hr.y * 0.72, 0.03))
		crest.basis = Basis(Vector3.RIGHT, -0.1)

	# Mandibles: curved, pinching inward. Soldiers get long toothed ones.
	var ml: float = spec.get("mandible", 1.0)
	for sx in [-1.0, 1.0]:
		var piv := _node(head, "Mandible", head_center + Vector3(sx * hr.x * 0.45, -hr.y * 0.35,
				-hr.z * 0.85))
		var mesh := _mesh("ant_mandible_%s_%s" % [ml, sx], func(): return _mandible(sx, ml, soldier))
		_part(piv, mesh, Mat.chitin(pal.head.darkened(0.35), team, 0.0, {"roughness": 0.2}), Vector3.ZERO)
		rig.mandibles.append(piv)

	# Elbowed antennae.
	for sx in [-1.0, 1.0]:
		var piv := _node(head, "Antenna", head_center + Vector3(sx * hr.x * 0.35, hr.y * 0.45,
				-hr.z * 0.7))
		var path := Kit.smooth_path(
			PackedVector3Array([Vector3.ZERO, Vector3(sx * 0.05, 0.1, -0.02), Vector3(sx * 0.08, 0.2, 0.0),
				Vector3(sx * 0.12, 0.2, -0.1), Vector3(sx * 0.14, 0.15, -0.24), Vector3(sx * 0.15, 0.11, -0.29)]),
			PackedFloat32Array([0.018, 0.016, 0.015, 0.013, 0.015, 0.024]), 3)
		_part(piv, _mesh("ant_antenna_%s" % sx, func(): return Kit.tube(path[0], path[1], 8)), leg_m,
				Vector3.ZERO)
		rig.antennae.append(piv)

	if soldier:
		# Thorax spines and team pauldrons: the soldier's armoured silhouette.
		for sx in [-1.0, 1.0]:
			var sp := _part(body, _mesh("ant_spine", func(): return Kit.tube(
					PackedVector3Array([Vector3.ZERO, Vector3(0, 0.1, 0.03), Vector3(0, 0.18, 0.1)]),
					PackedFloat32Array([0.04, 0.025, 0.004]), 8)), body_m, Vector3(sx * 0.07, 0.1, 0.06))
			sp.basis = Basis(Vector3.BACK, -sx * 0.35)
			var pd := _part(body, _mesh("ant_pauldron", func(): return Kit.ellipsoid(
					Vector3(0.1, 0.05, 0.13))), team_m, Vector3(sx * 0.12, 0.09, -0.08))
			pd.basis = Basis(Vector3.BACK, -sx * 0.5)

	# Six legs. Tripod gait: front-right, mid-left, rear-right move together.
	var yaws := [0.6, -0.05, -0.65]
	var lens := [0.85, 0.95, 1.15]
	var thick: float = 1.3 if soldier else 1.0
	for pair in 3:
		for side_i in 2:
			var sx := 1.0 if side_i == 0 else -1.0
			var hip := Vector3(sx * tw * 0.75, -0.05, -0.1 + pair * 0.1)
			var mesh := _mesh("ant_leg_%d_%s" % [pair, thick], func(): return _leg(
					lens[pair], hip_h - 0.05, thick, 0.16, false))
			_add_leg(rig, body, hip, mesh, leg_m, yaws[pair], sx, pair)
	rig.swing_amp = 0.42
	rig.finalize()
	return root


static func spider(spec: Dictionary, team: Color) -> Node3D:
	var pal := SPIDER_PALETTE
	var fighter: bool = spec.get("fighter", false)
	var hip_h := 0.26
	var root := _root(spec)
	var rig := root as Rig
	rig.stride = 0.7
	rig.swing_amp = 0.3
	rig.lift_amp = 0.32

	var body_m := Mat.chitin(pal.body, team, 0.0, {"mottling": 0.25})
	var abd_m := Mat.chitin(pal.abdomen, team, 0.0, {"mottling": 0.35, "mottle_scale": 9.0,
			"clearcoat": 0.3, "roughness": 0.55, "band_freq": 0.0})
	var leg_m := Mat.chitin(pal.leg, team, 0.0, {"band_freq": 5.0, "band_axis": Vector3(1, 0, 0),
			"band_strength": 0.55, "band_color": Color(0.62, 0.55, 0.6), "roughness": 0.5,
			"clearcoat": 0.3})
	var team_m := Mat.chitin(pal.body, team, 0.9, {"rim": 0.6, "roughness": 0.35})
	var eye_m := Mat.team_glow(team, 2.5)

	var body := _node(root, "Body", Vector3(0, hip_h, 0))
	rig.body = body
	# Cephalothorax: broad, flat, slightly heart-shaped.
	_part(body, _mesh("sp_prosoma", func(): return Kit.ellipsoid(Vector3(0.2, 0.12, 0.22),
			func(t: float) -> float: return 0.85 + 0.15 * sin(t * PI * 0.9))), body_m, Vector3.ZERO)
	if fighter:
		_part(body, _mesh("sp_shield", func(): return Kit.ellipsoid(Vector3(0.15, 0.05, 0.16))), team_m,
				Vector3(0, 0.1, 0.02))

	# Abdomen: big, round, raised at the back; team chevrons on top.
	var ar: Vector3 = spec.get("abdomen", Vector3(0.28, 0.25, 0.34))
	var abd := _node(body, "Abdomen", Vector3(0, 0.04, 0.2))
	abd.basis = Basis(Vector3.RIGHT, -0.3)
	rig.abdomen = abd
	var ac := Vector3(0, 0.06, ar.z * 0.95)
	_part(abd, _mesh("sp_abd_%s" % ar, func(): return Kit.ellipsoid(ar,
			func(t: float) -> float: return 1.0 - 0.2 * pow(1.0 - t, 2.0)))
			, abd_m, ac)
	for i in 3:
		var z := ac.z - ar.z * 0.45 + i * ar.z * 0.35
		var dz := (z - ac.z) / ar.z
		var y := ac.y + ar.y * sqrt(maxf(1.0 - dz * dz, 0.0)) - 0.015
		var w := ar.x * (0.6 - i * 0.12)
		var chev := _part(abd, _mesh("sp_chev_%d_%s" % [i, ar], func(): return _chevron(w)), team_m,
				Vector3(0, y, z))
		chev.basis = Basis(Vector3.RIGHT, -dz * 0.9)
	# Spinnerets.
	_part(abd, _mesh("sp_spin", func(): return Kit.ellipsoid(Vector3(0.05, 0.05, 0.06))),
			body_m, ac + Vector3(0, -ar.y * 0.3, ar.z * 0.92))

	# Head group: eyes, fangs, pedipalps (the front of the cephalothorax).
	var head := _node(body, "Head", Vector3(0, 0.02, -0.14))
	rig.head = head
	_part(head, _mesh("sp_ocular", func(): return Kit.ellipsoid(Vector3(0.12, 0.09, 0.1))), body_m,
			Vector3(0, 0.06, -0.05))
	var eyes := [[0.05, 0.11, -0.13, 0.04], [0.11, 0.09, -0.1, 0.028], [0.04, 0.15, -0.07, 0.022],
		[0.09, 0.14, -0.04, 0.02]]
	for e in eyes:
		for sx in [-1.0, 1.0]:
			_part(head, _mesh("sp_eye_%s" % e[3], func(): return Kit.ellipsoid(Vector3.ONE * e[3], Callable(),
					1.0, 6, 8)), eye_m, Vector3(sx * e[0], e[1], e[2]))
	var fang_s := 1.5 if fighter else 1.0
	for sx in [-1.0, 1.0]:
		var piv := _node(head, "Fang", Vector3(sx * 0.05, -0.01, -0.12))
		_part(piv, _mesh("sp_chel_%s" % fang_s, func(): return Kit.ellipsoid(
				Vector3(0.045, 0.06, 0.05) * fang_s)), body_m, Vector3(0, -0.02, -0.02))
		_part(piv, _mesh("sp_fang_%s_%s" % [fang_s, sx], func(): return Kit.tube(PackedVector3Array([
				Vector3(0, -0.05, -0.04) * fang_s, Vector3(-sx * 0.01, -0.1, -0.07) * fang_s,
				Vector3(-sx * 0.03, -0.13, -0.04) * fang_s]),
				PackedFloat32Array([0.025 * fang_s, 0.016 * fang_s, 0.003]), 8)),
				Mat.chitin(pal.fang, team, 0.0, {"roughness": 0.12}), Vector3.ZERO)
		rig.mandibles.append(piv)
		var palp := _node(head, "Palp", Vector3(sx * 0.1, -0.02, -0.1))
		var path := Kit.smooth_path(PackedVector3Array([Vector3.ZERO, Vector3(sx * 0.04, 0.06, -0.08),
				Vector3(sx * 0.05, 0.02, -0.16), Vector3(sx * 0.04, -0.06, -0.2)]),
				PackedFloat32Array([0.03, 0.028, 0.025, 0.03]), 3)
		_part(palp, _mesh("sp_palp_%s" % sx, func(): return Kit.tube(path[0], path[1], 8)), leg_m,
				Vector3.ZERO)
		rig.antennae.append(palp)
	rig.mandible_open = 0.35

	# Eight legs, knees high above the body: the spider silhouette.
	var yaws := [0.95, 0.35, -0.25, -0.85]
	var lens := [1.15, 1.0, 0.95, 1.1]
	var thick: float = 1.15 if fighter else 0.85
	for pair in 4:
		for side_i in 2:
			var sx := 1.0 if side_i == 0 else -1.0
			var hip := Vector3(sx * 0.15, -0.01, -0.12 + pair * 0.075)
			var mesh := _mesh("sp_leg_%d_%s" % [pair, thick], func(): return _leg(
					lens[pair], hip_h - 0.01, thick, 0.3, fighter))
			_add_leg(rig, body, hip, mesh, leg_m, yaws[pair], sx, pair)
	rig.finalize()
	return root


# --- pieces ---

## One leg along +X from the hip pivot, foot resting on the ground (y = -drop).
## `knee_h` is how high the knee rises above the hip; spiders use a high knee.
static func _leg(length: float, drop: float, thick: float, knee_h: float, hairy: bool) -> ArrayMesh:
	var L := length * 0.62
	var ctrl := PackedVector3Array([
		Vector3(0, 0, 0), Vector3(L * 0.22, knee_h * 0.6, 0), Vector3(L * 0.42, knee_h, 0),
		Vector3(L * 0.68, knee_h * 0.35 - drop * 0.35, 0), Vector3(L * 0.88, -drop * 0.8, 0),
		Vector3(L * 1.0, -drop + 0.012, 0)])
	var r := PackedFloat32Array([0.04, 0.05, 0.034, 0.03, 0.022, 0.016])
	for i in r.size():
		r[i] *= thick
	var path := Kit.smooth_path(ctrl, r, 3)
	var st := SurfaceTool.new()
	st.create_from(Kit.tube(path[0], path[1], 9, 0.75), 0)
	# Knee knob: reads as a jointed chitin limb instead of a bent hose.
	var kr := r[2] * 1.35
	st.append_from(Kit.ellipsoid(Vector3(kr, kr, kr), Callable(), 0.75, 6, 8), 0,
			Transform3D(Basis.IDENTITY, ctrl[2]))
	if hairy:
		# Stiff bristles on the femur and tibia: tarantula-style menace.
		for i in range(1, 5):
			var a: Vector3 = ctrl[i - 1].lerp(ctrl[i], 0.5)
			for k in 2:
				var dir := Vector3(0.3 if k == 0 else -0.2, 1.0, 0.6 if k == 0 else -0.6).normalized()
				var bristle := Kit.tube(PackedVector3Array([a, a + dir * 0.07]),
						PackedFloat32Array([0.012 * thick, 0.002]), 5, 0.9, false, false)
				st.append_from(bristle, 0, Transform3D.IDENTITY)
	return st.commit()


## Curved mandible in pivot space, pinching toward the midline.
static func _mandible(sx: float, ml: float, toothed: bool) -> ArrayMesh:
	var ctrl := PackedVector3Array([Vector3.ZERO, Vector3(sx * 0.03, 0, -0.08) * ml,
			Vector3(sx * 0.0, 0, -0.15) * ml, Vector3(-sx * 0.07, -0.01, -0.19) * ml])
	var path := Kit.smooth_path(ctrl, PackedFloat32Array([0.04, 0.034, 0.024, 0.006]), 4)
	var mesh := Kit.tube(path[0], path[1], 8)
	if not toothed:
		return mesh
	var st := SurfaceTool.new()
	st.create_from(mesh, 0)
	for t in [0.35, 0.6]:
		var p: Vector3 = ctrl[1].lerp(ctrl[2], t) if t < 0.5 else ctrl[2].lerp(ctrl[3], t - 0.3)
		var tooth := Kit.tube(PackedVector3Array([p, p + Vector3(-sx * 0.05, 0, -0.01) * ml]),
				PackedFloat32Array([0.016, 0.002]), 5, 0.9, false, false)
		st.append_from(tooth, 0, Transform3D.IDENTITY)
	return st.commit()


## Closed ring around an elliptical cross-section (gaster band).
static func _ring_mesh(rx: float, ry: float, r: float) -> ArrayMesh:
	var pts := PackedVector3Array()
	var rs := PackedFloat32Array()
	for i in 25:
		var a := float(i) / 24 * TAU
		pts.append(Vector3(cos(a) * rx, sin(a) * ry, 0))
		rs.append(r)
	return Kit.tube(pts, rs, 6, 0.8, false, false)


## Flat V-shaped marking pointing forward, sitting on a curved back.
static func _chevron(w: float) -> ArrayMesh:
	var pts := PackedVector3Array([Vector3(-w, -0.01, 0.04), Vector3(-w * 0.5, 0.0, 0.0),
			Vector3(0, 0.01, -0.05), Vector3(w * 0.5, 0.0, 0.0), Vector3(w, -0.01, 0.04)])
	var path := Kit.smooth_path(pts, PackedFloat32Array([0.012, 0.024, 0.03, 0.024, 0.012]), 3)
	return Kit.tube(path[0], path[1], 6, 0.9)


static func _add_leg(rig: Rig, body: Node3D, hip: Vector3, mesh: Mesh, mat: Material,
		yaw_right: float, sx: float, pair: int) -> void:
	var pivot := _node(body, "Leg", hip)
	var yaw := yaw_right if sx > 0.0 else PI - yaw_right
	pivot.basis = Basis(Vector3.UP, yaw)
	_part(pivot, mesh, mat, Vector3.ZERO)
	# Alternating gait: neighbours and opposite legs are half a cycle apart.
	var phase := PI if (pair + (0 if sx > 0.0 else 1)) % 2 == 1 else 0.0
	rig.legs.append({"pivot": pivot, "yaw": yaw, "side": sx, "phase": phase})


static func _root(spec: Dictionary) -> Node3D:
	var root: Node3D = Rig.new()
	root.name = String(spec.get("key", "Insect")).to_pascal_case()
	root.scale = Vector3.ONE * float(spec.get("scale", 1.0))
	return root


static func _node(parent: Node3D, n: String, pos: Vector3) -> Node3D:
	var node := Node3D.new()
	node.name = n
	node.position = pos
	parent.add_child(node, true)
	return node


static func _part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi, true)
	return mi


static func _mesh(key: String, make: Callable) -> Mesh:
	if not _meshes.has(key):
		_meshes[key] = make.call()
	return _meshes[key]
