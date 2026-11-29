## Leech body plan for the parasite brood (docs/PARASITES.md): a long,
## flattened, many-ringed slimy body with a toothed oral sucker in front and
## a big caudal sucker behind, a row of eye dots and glowing bile glands
## along the flanks. Unlike leech_anatomy.gd (the fixed placeholder) it
## takes a palette, length and gland count. No legs: it creeps.
##
## SPEC keys: length, width, palette {body, dark, glow}, glands (count),
## tier, scale, attack_anim.
extends RefCounted

const Kit := preload("res://scripts/models/mesh_kit.gd")
const Mat := preload("res://scripts/models/chitin_materials.gd")
const Rig := preload("res://scripts/models/insect_rig.gd")
const SkinB := preload("res://scripts/models/skin_builder.gd")
const I := preload("res://scripts/models/insect_builder.gd")
const T := preload("res://scripts/models/tier_finish.gd")

const PALETTE := {"body": Color(0.32, 0.36, 0.14), "dark": Color(0.1, 0.06, 0.05), "glow": Color(0.78, 0.95, 0.22)}


static func build(spec: Dictionary, team: Color) -> Node3D:
	var key := "pleech|%s|%s|%s" % [spec.get("length", 1.0), spec.get("width", 1.0), spec.get("glands", 4)]
	var tmpl: Dictionary = I._templates.get(key, {})
	if tmpl.is_empty():
		tmpl = _template(spec)
		I._templates[key] = tmpl
	var pal := PALETTE.duplicate()
	pal.merge(spec.get("palette", {}), true)
	var tier := T.tier_of(spec)
	var mats := {
		"body": I._chitin(pal.body, team, T.mix({"clearcoat": 1.0, "clearcoat_roughness": 0.02, "translucency": 0.55,
			"band_freq": 30.0, "band_axis": Vector3(0, 0, 1), "band_strength": 0.35, "band_color": pal.body.darkened(0.5),
			"team_plate_mix": 0.8, "mottling": 0.3, "mottle_scale": 12.0, "pitting": 0.0}, T.plate(tier, pal.glow))),
		"dark": I._chitin(pal.dark, team, {"roughness": 0.25, "clearcoat": 1.0, "pitting": 0.0}),
		"eye": I._eye(team, 1.1),
		"sac": Mat.glow(pal.glow, 1.0 * T.GLOW_GAIN[tier], {"skinned": true, "base_color": pal.glow.darkened(0.5),
			"translucency": 0.9, "fresnel_glow": 1.3, "glow_pulse": T.PULSE[tier]}),
	}
	var root := I._instance(spec, tmpl, mats)
	var rig := root as Rig
	rig.melee_style = "bite"
	rig.ranged_style = "spit"
	rig.default_kind = str(spec.get("attack", "melee"))
	rig.bob_amp = 0.03
	rig.attack_anim = str(spec.get("attack_anim", ""))
	rig.finalize()
	return root


static func _template(sp: Dictionary) -> Dictionary:
	var L: float = sp.get("length", 1.0)
	var W: float = sp.get("width", 1.0)
	var glands: int = sp.get("glands", 4)
	var b := SkinB.new()
	var body := b.bone("Body", 0, Transform3D(Basis.IDENTITY, Vector3(0, 0.1 * W, 0)))
	var abd := b.bone("Abdomen", body, Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.05 * L)))
	var head := b.bone("Head", body, Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.42 * L)))
	# Front half on Body, rear half on Abdomen: many fine rings (creases).
	for half in 2:
		var spine := PackedVector3Array()
		var rx := PackedFloat32Array()
		var ry := PackedFloat32Array()
		for i in 13:
			var t := float(i) / 12.0
			var u := t * 0.5 + half * 0.5
			var crease := 0.92 if i % 2 == 1 else 1.0
			var fat := 0.35 + 0.65 * sin(lerpf(0.1, 0.95, u) * PI)
			var z := lerpf(-0.42, 0.55, u) * L - (0.05 * L if half == 1 else 0.0)
			spine.append(Vector3(sin(u * PI * 2.0) * 0.04 * L, 0.0, z))
			rx.append(0.17 * W * fat * crease)
			ry.append(0.065 * W * fat * crease)
		var key := "pl_half|%s|%s|%d" % [L, W, half]
		b.add(abd if half == 1 else body, I._cached(key, func() -> Mesh:
			return Kit.paint_plate(Kit.loft(spine, rx, ry, 16, 3), func(p: Vector3) -> float:
				return smoothstep(0.03 * W, 0.06 * W, p.y) * (1.0 - smoothstep(0.02, 0.04, absf(absf(p.x) - 0.06 * W))))), "body")
	# Caudal sucker: a wide disc with a ring lip.
	b.add(abd, I._cached("pl_caudal|%s" % W, func() -> Mesh: return Kit.merge([
			[Kit.ellipsoid(Vector3(0.15, 0.035, 0.15) * W, Callable(), 0.5, 12, 14)],
			[I._ring_mesh(0.14 * W, 0.14 * W, 0.015 * W), Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, -0.02 * W, 0))]])),
			"dark", Transform3D(Basis.IDENTITY, Vector3(0, -0.06 * W, 0.5 * L)))
	# Oral sucker with a ring of teeth.
	b.add(head, I._cached("pl_oral|%s" % W, func() -> Mesh:
		var roots := PackedVector3Array()
		var dirs := PackedVector3Array()
		for i in 10:
			var a := float(i) / 10.0 * TAU
			roots.append(Vector3(cos(a) * 0.055 * W, sin(a) * 0.035 * W, -0.07 * W))
			dirs.append(Vector3(-cos(a) * 0.4, -sin(a) * 0.4, -0.8))
		return Kit.merge([[Kit.ellipsoid(Vector3(0.08, 0.055, 0.09) * W, Callable(), 0.5, 10, 12)],
			[Kit.bristles(roots, dirs, 0.03 * W, 0.006 * W)]])), "dark")
	for i in 4:
		for sx in [-1.0, 1.0]:
			b.add(head, I._cached("pl_eye", func() -> Mesh: return Kit.ellipsoid(Vector3.ONE * 0.012, Callable(), 1.0, 5, 6)), "eye",
					Transform3D(Basis.IDENTITY, Vector3(sx * (0.018 + i * 0.01) * W, 0.045 * W, 0.0 + i * 0.022)))
	# Bile glands: glowing beads down both flanks.
	for i in glands:
		var z := lerpf(-0.25, 0.4, float(i) / maxf(1.0, glands - 1.0)) * L
		for sx in [-1.0, 1.0]:
			b.add(body if z < 0.05 * L else abd, I._cached("pl_gland|%s" % W, func() -> Mesh:
				return Kit.ellipsoid(Vector3(0.025, 0.02, 0.03) * W, Callable(), 0.9, 6, 8)), "sac",
				Transform3D(Basis.IDENTITY, Vector3(sx * 0.14 * W, 0.03 * W, z - (0.05 * L if z >= 0.05 * L else 0.0))))
	var tmpl := b.commit()
	tmpl.rig = {"body": body, "head": head, "abdomen": abd, "mandibles": [], "antennae": [], "funiculi": [], "legs": []}
	return tmpl
