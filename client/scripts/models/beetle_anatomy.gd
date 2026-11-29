## Beetle body plan (ant faction capital: the rhino beetle). Unlike the ants:
## a broad domed pronotum with a forward horn, a big curved head horn, hard
## glossy elytra covering the abdomen (team plates, gold seam at tier 3),
## short thick spiny legs and short clubbed antennae.
##
## Spec keys: horn (length factor), elytra (Vector3 radii), tier, legs,
## mortar (abdomen cannon, bombardier), catapult (a launch arm on the back
## with an acid sac in its cup and a plated head: the Catapult Beetle).
extends RefCounted

const Kit := preload("res://scripts/models/mesh_kit.gd")
const Mat := preload("res://scripts/models/chitin_materials.gd")
const Rig := preload("res://scripts/models/insect_rig.gd")
const SkinB := preload("res://scripts/models/skin_builder.gd")
const I := preload("res://scripts/models/insect_builder.gd")

const SHAPE_KEYS := ["horn", "elytra", "tier", "legs", "mortar", "catapult"]
const SHELL := Color(0.13, 0.07, 0.04)


static func build(spec: Dictionary, team: Color) -> Node3D:
	var key := "beetle|" + I.shape_key(spec, SHAPE_KEYS)
	var tmpl: Dictionary = I._templates.get(key, {})
	if tmpl.is_empty():
		tmpl = _template(spec)
		I._templates[key] = tmpl
	var mortar: bool = spec.get("mortar", false) or spec.get("catapult", false)
	# "shell" recolours the carapace (termite Mound Beetle: baked mud).
	var shell: Color = spec.get("shell", Color(0.05, 0.06, 0.1) if mortar else SHELL)
	var mats := {
		"sac": Mat.glow(Color(0.6, 1.0, 0.25), 0.6, {"base_color": Color(0.35, 0.55, 0.1), "translucency": 0.9, "skinned": true,
			"fresnel_glow": 1.5, "roughness": 0.2, "clearcoat": 1.0}),
		"body": I._chitin(shell, team, {"clearcoat": 1.0, "clearcoat_roughness": 0.05, "roughness": 0.25, "pitting": 0.25,
			"pit_scale": 40.0, "specular": 0.7}),
		"armor": I._chitin(shell.lerp(Color(0.25, 0.2, 0.2), 0.3), team, {"team_plate_mix": 0.85, "clearcoat": 1.0,
			"clearcoat_roughness": 0.04, "roughness": 0.2, "striae": 0.3, "striae_freq": 70.0, "specular": 0.8,
			"band_freq": 6.0 if mortar else 0.0, "band_axis": Vector3(0, 0, 1), "band_strength": 0.8,
			"band_color": Color(0.9, 0.45, 0.1)}),
		"leg": I._chitin(SHELL.lightened(0.05), team, {"roughness": 0.35, "clearcoat": 0.8, "pitting": 0.2}),
		"dark": I._chitin(Color(0.05, 0.03, 0.02), team, {"roughness": 0.15, "clearcoat": 1.0}),
		"eye": I._eye(team),
		"trim": I._chitin(Color(0.85, 0.63, 0.22), team, {"roughness": 0.2, "clearcoat": 1.0, "specular": 0.9,
			"team_plate_mix": 0.0}),
	}
	var root := I._instance(spec, tmpl, mats)
	var rig := root as Rig
	rig.stride = 0.5
	rig.step_height = 0.06
	rig.full_walk_speed = 0.4
	rig.melee_style = "bite"
	rig.default_kind = "melee"
	rig.bob_amp = 0.01
	rig.attack_anim = str(spec.get("attack_anim", ""))
	if mortar:
		# Siege: a heavy, slow walk; deploys to fire and vents steam.
		rig.siege = true
		rig.stride = 0.38
		rig.step_height = 0.05
		rig.bob_amp = 0.022
		rig.muzzle = tmpl.get("muzzle", Vector3.ZERO)
	rig.finalize()
	return root


static func _template(sp: Dictionary) -> Dictionary:
	var b := SkinB.new()
	var tier: int = sp.get("tier", 3)
	var mortar: bool = sp.get("mortar", false)
	var catapult: bool = sp.get("catapult", false)
	var horn: float = sp.get("horn", 1.0)
	var er: Vector3 = sp.get("elytra", Vector3(0.27, 0.2, 0.36))
	var lf: float = sp.get("legs", 1.0)
	var hip_h := 0.26
	var body := b.bone("Body", 0, Transform3D(Basis.IDENTITY, Vector3(0, hip_h, 0)))
	# Pronotum: a wide glossy dome with a short forward horn.
	b.add(body, I._cached("bt_pronotum", func() -> Mesh: return Kit.merge([
			[Kit.ellipsoid(Vector3(0.22, 0.15, 0.17), func(t: float) -> float: return 0.85 + 0.15 * sin(t * PI), 0.55, 16, 18)],
			[Kit.tube(PackedVector3Array([Vector3(0, 0.1, -0.05), Vector3(0, 0.16, -0.14), Vector3(0, 0.18, -0.2)]),
				PackedFloat32Array([0.05, 0.03, 0.004]), 8), Transform3D.IDENTITY]])), "body", Transform3D(Basis.IDENTITY, Vector3(0, 0.03, -0.1)))
	# Elytra: two hard wing covers over the abdomen, team-plated.
	var abd := b.bone("Abdomen", body, Transform3D(Basis(Vector3.RIGHT, 0.06), Vector3(0, 0.02, 0.06)))
	for sx in [-1.0, 1.0]:
		b.add(abd, I._cached("bt_elytron|%s|%s" % [er, sx], func() -> Mesh:
			var m := Kit.ellipsoid(Vector3(er.x * 0.55, er.y, er.z), func(t: float) -> float: return 1.0 - 0.3 * pow(1.0 - t, 2.0), 0.5, 16, 18)
			return Kit.paint_plate(m, func(p: Vector3) -> float: return smoothstep(er.y * 0.2, er.y * 0.6, p.y) * (1.0 - smoothstep(er.z * 0.6, er.z * 0.85, absf(p.z))))),
				"armor", Transform3D(Basis.IDENTITY, Vector3(sx * er.x * 0.47, 0.03, er.z * 0.95)))
	b.add(abd, I._cached("bt_belly|%s" % er, func() -> Mesh: return Kit.ellipsoid(Vector3(er.x * 0.85, er.y * 0.6, er.z * 0.95), Callable(), 0.5, 12, 14)),
			"body", Transform3D(Basis.IDENTITY, Vector3(0, -0.04, er.z * 0.95)))
	var muzzle := Vector3.ZERO
	if mortar:
		# The mortar: a barrel at the abdomen tip pointing up and back over a
		# glowing acid sac, two steam vents beside it.
		var base := Vector3(0, er.y * 0.75, er.z * 1.65)
		var dir := Vector3(0, 0.85, 0.5).normalized()
		b.add(abd, I._cached("bt_mortar|%s" % er, func() -> Mesh: return Kit.merge([
				[Kit.tube(PackedVector3Array([base, base + dir * 0.22, base + dir * 0.42]), PackedFloat32Array([0.11, 0.1, 0.12]), 10)],
				[I._ring_mesh(0.13, 0.13, 0.025), Transform3D(Basis.looking_at(dir, Vector3.FORWARD), base + dir * 0.42)]])), "dark")
		b.add(abd, I._cached("bt_sac|%s" % er, func() -> Mesh: return Kit.ellipsoid(Vector3(0.16, 0.14, 0.18), Callable(), 0.8, 12, 14)),
				"sac", Transform3D(Basis.IDENTITY, Vector3(0, er.y * 0.2, er.z * 1.55)))
		for sx in [-1.0, 1.0]:
			b.add(abd, I._cached("bt_vent_%s" % sx, func() -> Mesh: return Kit.tube(PackedVector3Array([Vector3.ZERO, Vector3(sx * 0.05, 0.08, 0.06)]),
					PackedFloat32Array([0.035, 0.03]), 6)), "dark", Transform3D(Basis.IDENTITY, base + Vector3(sx * 0.14, -0.05, -0.05)))
		muzzle = b.global_rest(abd) * (base + dir * 0.46)
	if catapult:
		muzzle = _launch_arm(b, abd, er)
	if tier >= 3:
		b.add(abd, I._cached("bt_seam|%s" % er, func() -> Mesh: return Kit.tube(PackedVector3Array([Vector3(0, er.y * 1.02, 0.02),
				Vector3(0, er.y * 1.04, er.z * 0.95), Vector3(0, er.y * 0.7, er.z * 1.8)]), PackedFloat32Array([0.012, 0.012, 0.008]), 6)),
				"trim", Transform3D(Basis.IDENTITY, Vector3(0, 0.03, 0.0)))
	# Head with the great curved horn (the bombardier has a short blunt head).
	var head := b.bone("Head", body, Transform3D(Basis(Vector3.RIGHT, -0.1), Vector3(0, 0.0, -0.26)))
	if mortar or catapult:
		horn = 0.15
	if catapult:
		# Plated head: a riveted bronze helmet over the brow.
		b.add(head, I._cached("bt_helm", func() -> Mesh: return Kit.ellipsoid(Vector3(0.12, 0.06, 0.1), Callable(), 0.5, 12, 12)),
				"trim", Transform3D(Basis(Vector3.RIGHT, -0.25), Vector3(0, 0.05, -0.05)))
	b.add(head, I._cached("bt_head|%s" % horn, func() -> Mesh:
		var path := Kit.smooth_path(PackedVector3Array([Vector3(0, 0.02, -0.06), Vector3(0, 0.08, -0.2) * Vector3(1, horn, horn),
				Vector3(0, 0.25, -0.28) * Vector3(1, horn, horn), Vector3(0, 0.38, -0.2) * Vector3(1, horn, horn)]),
				PackedFloat32Array([0.06, 0.045, 0.03, 0.004]), 5)
		return Kit.merge([[Kit.ellipsoid(Vector3(0.1, 0.075, 0.09), Callable(), 0.55, 12, 14), Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.05))],
			[Kit.tube(path[0], path[1], 9)]])), "dark")
	for sx in [-1.0, 1.0]:
		b.add(head, I._cached("bt_eye", func() -> Mesh: return Kit.ellipsoid(Vector3(0.025, 0.03, 0.03), Callable(), 0.9, 8, 10)), "eye",
				Transform3D(Basis.IDENTITY, Vector3(sx * 0.085, 0.02, -0.07)))
	var ants: Array[int] = []
	for sx in [-1.0, 1.0]:
		var a := b.bone("Antenna", head, Transform3D(Basis.IDENTITY, Vector3(sx * 0.07, -0.01, -0.12)))
		b.add(a, I._cached("bt_ant_%s" % sx, func() -> Mesh: return Kit.merge([
				[Kit.tube(PackedVector3Array([Vector3.ZERO, Vector3(sx * 0.06, 0.02, -0.06)]), PackedFloat32Array([0.01, 0.009]), 5)],
				[Kit.ellipsoid(Vector3(0.02, 0.012, 0.03), Callable(), 0.8, 6, 8), Transform3D(Basis.IDENTITY, Vector3(sx * 0.075, 0.025, -0.08))]])), "leg")
		ants.append(a)
	# Six short, thick, spiny legs.
	var yaws := [0.75, -0.05, -0.7]
	var legs := []
	for pair in 3:
		for side_i in 2:
			var sx := 1.0 if side_i == 0 else -1.0
			legs.append(I._build_leg(b, body, {"hip": Vector3(sx * 0.13, -0.06, -0.12 + pair * 0.12), "yaw": yaws[pair] if sx > 0.0 else PI - yaws[pair],
				"coxa": Vector2(0.05, -0.03), "l1": 0.22 * lf, "l2": 0.22 * lf, "l3": 0.16 * lf, "r": 0.035, "ta": 0.4, "reach": 0.62,
				"side": sx, "pair": pair, "offset": 0.0 if (pair + side_i) % 2 == 0 else 0.5, "spur": true, "spines": 2,
				"body_y": hip_h, "kind": "beetle%s" % lf}))
	var tmpl := b.commit()
	tmpl.rig = {"body": body, "head": head, "abdomen": abd, "mandibles": [], "antennae": ants, "funiculi": [], "legs": legs}
	tmpl.muzzle = muzzle
	return tmpl


## Catapult Beetle: an arm hinged on the elytra seam that leans back over the
## abdomen, a cup at its tip holding a glowing acid sac, two brace struts.
## The arm rides the abdomen bone, so the lob's curl cocks and swings it and
## pump swells and empties the sac. Returns the muzzle (cup) point.
static func _launch_arm(b, abd: int, er: Vector3) -> Vector3:
	var hinge := Vector3(0, er.y * 1.0, er.z * 0.35)
	var tip := hinge + Vector3(0, 0.34, 0.42)
	b.add(abd, I._cached("bt_arm|%s" % er, func() -> Mesh: return Kit.merge([
			[Kit.tube(PackedVector3Array([hinge, hinge.lerp(tip, 0.5) + Vector3(0, 0.04, 0), tip]), PackedFloat32Array([0.045, 0.04, 0.035]), 8)],
			[Kit.ellipsoid(Vector3(0.1, 0.05, 0.1), Callable(), 0.6, 10, 10), Transform3D(Basis.IDENTITY, tip + Vector3(0, 0.03, 0))]])), "dark")
	for sx in [-1.0, 1.0]:
		b.add(abd, I._cached("bt_strut|%s|%s" % [er, sx], func() -> Mesh: return Kit.tube(PackedVector3Array([hinge + Vector3(sx * 0.14, -0.04, 0.1),
				hinge.lerp(tip, 0.45)]), PackedFloat32Array([0.025, 0.02]), 6)), "trim")
	b.add(abd, I._cached("bt_cup_sac", func() -> Mesh: return Kit.ellipsoid(Vector3(0.08, 0.07, 0.08), Callable(), 0.8, 10, 10)),
			"sac", Transform3D(Basis.IDENTITY, tip + Vector3(0, 0.08, 0)))
	return b.global_rest(abd) * (tip + Vector3(0, 0.12, 0))
