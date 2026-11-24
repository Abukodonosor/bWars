## Builds the ant and spider unit models from small spec dictionaries.
##
## Anatomy follows the real animals closely enough to read as "an ant" up
## close (heart-shaped head with compound eyes, elbowed antennae ending in a
## club, toothed mandibles, pronotum/propodeum humps, a petiole scale, a
## shingled gaster, five-segment tarsi with claws) while keeping chunky
## proportions so the silhouette survives RTS distance.
##
## Each model is one skinned mesh (skin_builder.gd) posed by insect_rig.gd.
## Geometry is cached per shape key; materials per team. Team colour lives on
## armour plates (pronotum, first gaster tergite, soldier head crest, spider
## abdomen pattern) painted into the mesh, so species colour still reads.
##
## Layout (model space, before the root's scale): origin on the ground under
## the body, forward -Z, a worker ant is ~1.2 long (sim unit radius 0.5).
extends RefCounted

const Kit := preload("res://scripts/models/mesh_kit.gd")
const Mat := preload("res://scripts/models/chitin_materials.gd")
const Rig := preload("res://scripts/models/insect_rig.gd")
const SkinB := preload("res://scripts/models/skin_builder.gd")

static var _meshes: Dictionary = {}
static var _templates: Dictionary = {}

## Species palettes: body identity colour. Team colour goes on plates only.
const ANT_PALETTES := {
	"": {"body": Color(0.1, 0.07, 0.055), "head": Color(0.085, 0.06, 0.05),
		"gaster": Color(0.09, 0.065, 0.05), "leg": Color(0.12, 0.085, 0.065)},
	"red_ants": {"body": Color(0.55, 0.16, 0.07), "head": Color(0.48, 0.13, 0.06),
		"gaster": Color(0.24, 0.07, 0.04), "leg": Color(0.5, 0.17, 0.08)},
	"yellow_ants": {"body": Color(0.82, 0.55, 0.16), "head": Color(0.74, 0.46, 0.12),
		"gaster": Color(0.85, 0.6, 0.2), "leg": Color(0.75, 0.5, 0.16)},
}
const SPIDER_PALETTE := {
	"body": Color(0.16, 0.11, 0.09), "abdomen": Color(0.2, 0.14, 0.11),
	"leg": Color(0.15, 0.1, 0.085), "fang": Color(0.04, 0.03, 0.03), "band": Color(0.55, 0.45, 0.36),
}
const EYE_DARK := Color(0.02, 0.02, 0.025)


# --- materials ---

static func _chitin(c: Color, team: Color, extra := {}) -> ShaderMaterial:
	var p := {"roughness": 0.48, "clearcoat": 0.7, "clearcoat_roughness": 0.12, "specular": 0.42,
		"rim": 0.22, "rim_tint": 0.4, "mottling": 0.07, "mottle_scale": 16.0, "paint_gradient": 0.22,
		"pitting": 0.35, "pit_scale": 75.0, "team_plate_mix": 0.72, "skinned": true}
	p.merge(extra, true)
	return Mat.chitin(c, team, 0.0, p)


static func _eye(team: Color, glint := 0.0) -> ShaderMaterial:
	return Mat.chitin(EYE_DARK, team, 0.0, {"roughness": 0.12, "clearcoat": 1.0, "clearcoat_roughness": 0.03,
		"specular": 1.0, "rim": 0.35, "rim_tint": 0.1, "mottling": 0.0, "facets": 0.8, "facet_scale": 150.0,
		"paint_gradient": 0.0, "pitting": 0.0, "skinned": true, "emission_color": team, "fresnel_glow": glint,
		"team_glow": "emission" if glint > 0.0 else ""})


# --- ants ---

static func ant(spec: Dictionary, team: Color) -> Node3D:
	var pal: Dictionary = ANT_PALETTES.get(spec.get("species", ""), ANT_PALETTES[""])
	var soldier: bool = spec.get("soldier", false)
	var hr: Vector3 = spec.get("head", Vector3(0.16, 0.12, 0.15))
	var gr: Vector3 = spec.get("gaster", Vector3(0.21, 0.18, 0.27))
	var ml: float = spec.get("mandible", 1.0)
	var glow: Variant = spec.get("gaster_glow")
	var key := "ant|%s|%s|%s|%s|%s" % [soldier, hr, gr, ml, glow != null]
	var tmpl: Dictionary = _templates.get(key, {})
	if tmpl.is_empty():
		tmpl = _ant_template(soldier, hr, gr, ml, glow != null)
		_templates[key] = tmpl

	var mats := {
		"body": _chitin(pal.body, team, {"striae": 0.25, "striae_freq": 110.0}),
		"head": _chitin(pal.head, team, {"striae": 0.35, "striae_freq": 140.0}),
		"gaster": _chitin(pal.gaster, team, {"clearcoat": 1.0, "roughness": 0.3, "pitting": 0.2,
			"band_freq": 0.0}),
		"leg": _chitin(pal.leg, team, {"translucency": 0.35, "pitting": 0.1, "rim": 0.3}),
		"dark": _chitin(pal.head.darkened(0.45), team, {"roughness": 0.25, "pitting": 0.0}),
		"eye": _eye(team),
	}
	if glow != null:
		# Acid-filled gaster: amber-green, lit from inside.
		mats.gaster = Mat.glow(glow, 0.35, {"base_color": pal.gaster.lerp(glow, 0.55), "fresnel_glow": 1.4,
			"clearcoat": 1.0, "roughness": 0.2, "translucency": 0.8, "pitting": 0.0, "team_plate_mix": 0.85, "skinned": true,
			"team_color": team})
	var root := _instance(spec, tmpl, mats)
	var rig := root as Rig
	rig.stride = 0.42
	rig.step_height = 0.075
	rig.full_walk_speed = 0.45
	rig.melee_style = "bite"
	rig.ranged_style = "spray"
	rig.default_kind = "ranged" if glow != null else "melee"
	rig.mandible_open = 0.45 if soldier else 0.35
	rig.finalize()
	return root


static func _ant_template(soldier: bool, hr: Vector3, gr: Vector3, ml: float, glowing: bool) -> Dictionary:
	var b := SkinB.new()
	var hip_h := 0.3
	var body := b.bone("Body", 0, Transform3D(Basis.IDENTITY, Vector3(0, hip_h, 0)))
	var tw := 1.2 if soldier else 1.0   # thorax width factor

	# Mesosoma: pronotum hump, mesonotum dip, propodeum: the ant profile.
	var spine := PackedVector3Array([Vector3(0, -0.02, -0.25), Vector3(0, 0.01, -0.21), Vector3(0, 0.04, -0.13),
		Vector3(0, 0.035, -0.05), Vector3(0, 0.0, 0.03), Vector3(0, 0.02, 0.1), Vector3(0, 0.01, 0.17),
		Vector3(0, -0.02, 0.21)])
	var rx := PackedFloat32Array([0.035, 0.075, 0.1, 0.09, 0.06, 0.07, 0.065, 0.03])
	var ry := PackedFloat32Array([0.035, 0.07, 0.095, 0.08, 0.055, 0.065, 0.06, 0.03])
	for i in rx.size():
		rx[i] *= tw
		ry[i] *= lerpf(1.0, tw, 0.6)
	var meso := _cached("ant_meso_%s" % tw, func() -> Mesh:
		var m := Kit.loft(spine, rx, ry, 18, 4)
		# Team armour on the pronotum shield: the part seen from above.
		return Kit.paint_plate(m, func(p: Vector3) -> float:
			return smoothstep(0.03, 0.07, p.y) * (1.0 - smoothstep(-0.07, -0.03, p.z)) * smoothstep(-0.22, -0.17, p.z)))
	b.add(body, meso, "body")
	if soldier:
		# Propodeal spines: paired thorns at the back of the thorax.
		b.add(body, _cached("ant_prop_spines", func() -> Mesh: return Kit.bristles(
				PackedVector3Array([Vector3(0.04, 0.06, 0.13), Vector3(-0.04, 0.06, 0.13)]),
				PackedVector3Array([Vector3(0.4, 1.0, 0.6), Vector3(-0.4, 1.0, 0.6)]), 0.09, 0.022)), "body")
	# Petiole: a narrow stalk with an upright scale, the ant "waist".
	b.add(body, _cached("ant_petiole", func() -> Mesh: return Kit.merge([
			[Kit.limb(0.09, 0.022, 0.02, 1.0, 8), Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(0, -0.01, 0.2))],
			[Kit.ellipsoid(Vector3(0.042, 0.06, 0.028), Callable(), 0.6, 8, 10), Transform3D(Basis(Vector3.RIGHT, 0.2), Vector3(0, 0.03, 0.25))]])),
			"body")

	# Gaster: four overlapping tergites (shingled profile), tipped down.
	var abd := b.bone("Abdomen", body, Transform3D(Basis(Vector3.RIGHT, 0.18), Vector3(0, 0.0, 0.29)))
	var gaster := _cached("ant_gaster_%s" % gr, func() -> Mesh:
		var m := Kit.ellipsoid(gr, func(t: float) -> float:
			var shingle := 0.94 + 0.06 * smoothstep(0.0, 1.0, fmod(t * 4.0 + 0.15, 1.0))
			return (1.0 - 0.3 * pow(1.0 - t, 3.0)) * shingle, 0.5, 32, 18)
		# First tergite in team colour: a coloured "saddle" visible from above.
		return Kit.paint_plate(m, func(p: Vector3) -> float:
			return smoothstep(0.0, gr.y * 0.35, p.y) * smoothstep(gr.z * 0.3, gr.z * 0.45, p.z) * (1.0 - smoothstep(gr.z * 0.62, gr.z * 0.75, p.z))))
	b.add(abd, gaster, "gaster", Transform3D(Basis.IDENTITY, Vector3(0, 0.02, gr.z * 0.95)))
	# Sparse setae on the rear tergites: fine detail that catches the light.
	b.add(abd, _cached("ant_setae_%s" % gr, func() -> Mesh:
		var roots := PackedVector3Array()
		var dirs := PackedVector3Array()
		var rng := RandomNumberGenerator.new()
		rng.seed = 11
		for i in 22:
			var a := rng.randf_range(-2.4, 2.4) + PI * 0.5
			var z := rng.randf_range(0.2, 0.95)
			var r := sqrt(maxf(1.0 - pow(z * 2.0 - 1.0, 2.0), 0.05))
			var p := Vector3(cos(a) * gr.x * r, sin(a) * gr.y * r, 0.02 + z * gr.z * 1.9)
			roots.append(p)
			dirs.append((Vector3(p.x, p.y, 0).normalized() + Vector3(0, 0, 0.7)).normalized())
		return Kit.bristles(roots, dirs, 0.05, 0.004)), "leg")

	# Head: broad, flattened, heart-shaped from above (occipital lobes), with
	# a clypeus over the mandibles and frontal carinae between the antennae.
	var head := b.bone("Head", body, Transform3D(Basis(Vector3.RIGHT, -0.08), Vector3(0, 0.05, -0.25)))
	var hc := Vector3(0, 0.0, -hr.z * 0.95)
	var head_mesh := _cached("ant_head_%s_%s" % [hr, soldier], func() -> Mesh:
		var parts := [[Kit.ellipsoid(hr, func(t: float) -> float: return 0.86 + 0.14 * sin(t * PI), 0.55, 16, 20),
			Transform3D(Basis.IDENTITY, hc)]]
		for sx in [-1.0, 1.0]:
			# Occipital lobes: the heart-shaped back of the head.
			parts.append([Kit.ellipsoid(Vector3(hr.x * 0.5, hr.y * 0.78, hr.z * 0.5), Callable(), 0.55, 10, 12),
				Transform3D(Basis.IDENTITY, hc + Vector3(sx * hr.x * 0.4, -hr.y * 0.1, hr.z * 0.38))])
		parts.append([Kit.ellipsoid(Vector3(hr.x * 0.5, hr.y * 0.32, hr.z * 0.25), Callable(), 0.6, 8, 10),
			Transform3D(Basis.IDENTITY, hc + Vector3(0, -hr.y * 0.3, -hr.z * 0.85))])
		var m := Kit.merge(parts)
		if not soldier:
			return m
		# Soldier crest: team armour over the whole crown of the head.
		return Kit.paint_plate(m, func(p: Vector3) -> float: return smoothstep(hr.y * 0.35, hr.y * 0.7, p.y - hc.y)))
	b.add(head, head_mesh, "head")
	# Compound eyes on the sides, slightly forward.
	var eye := _cached("ant_eye_%s" % hr, func() -> Mesh: return Kit.ellipsoid(
			Vector3(hr.x * 0.2, hr.y * 0.32, hr.z * 0.3), Callable(), 0.9, 10, 12))
	for sx in [-1.0, 1.0]:
		b.add(head, eye, "eye", Transform3D(Basis(Vector3.UP, sx * 0.35), hc + Vector3(sx * hr.x * 0.88, hr.y * 0.18, -hr.z * 0.2)))

	# Mandibles: flat toothed blades hinged at the front corners of the head.
	var mands: Array[int] = []
	for sx in [-1.0, 1.0]:
		var piv := b.bone("Mandible", head, Transform3D(Basis.IDENTITY,
				hc + Vector3(sx * hr.x * 0.45, -hr.y * 0.42, -hr.z * 0.78)))
		b.add(piv, _cached("ant_mand_%s_%s_%s" % [ml, sx, soldier], func() -> Mesh: return _mandible(sx, ml, soldier)), "dark")
		mands.append(piv)

	# Elbowed antennae: long scape up and back, then the funiculus forward
	# with a three-segment club.
	var ants: Array[int] = []
	var funs: Array[int] = []
	var scape_len := 0.2
	for sx in [-1.0, 1.0]:
		var socket := hc + Vector3(sx * hr.x * 0.25, hr.y * 0.4, -hr.z * 0.72)
		var scape := b.bone("Antenna", head, Transform3D(Basis.IDENTITY, socket))
		var sdir := Vector3(sx * 0.45, 0.6, 0.55).normalized()
		b.add(scape, _cached("ant_scape_%s" % sx, func() -> Mesh: return Kit.tube(
				PackedVector3Array([Vector3.ZERO, sdir * scape_len * 0.5, sdir * scape_len]),
				PackedFloat32Array([0.013, 0.012, 0.016]), 7)), "leg")
		var fun := b.bone("Funiculus", scape, Transform3D(Basis.IDENTITY, sdir * scape_len))
		b.add(fun, _cached("ant_funic_%s" % sx, func() -> Mesh: return _funiculus(sx)), "leg")
		ants.append(scape)
		funs.append(fun)

	# Six legs: coxa, femur, tibia (with spurs), five tarsomeres and claws.
	var hips := [Vector3(0, -0.05, -0.15), Vector3(0, -0.045, -0.02), Vector3(0, -0.04, 0.08)]
	var yaws := [0.8, -0.05, -0.72]
	var l1 := [0.24, 0.26, 0.31]
	var l2 := [0.24, 0.27, 0.33]
	var l3 := [0.2, 0.22, 0.26]
	var thick := 1.25 if soldier else 1.0
	var legs := []
	for pair in 3:
		for side_i in 2:
			var sx := 1.0 if side_i == 0 else -1.0
			var spec := {"hip": hips[pair] + Vector3(sx * 0.055 * tw, 0, 0),
				"yaw": yaws[pair] if sx > 0.0 else PI - yaws[pair], "coxa": Vector2(0.05, -0.035),
				"l1": l1[pair], "l2": l2[pair], "l3": l3[pair], "r": 0.022 * thick, "ta": 0.45,
				"reach": 0.64, "side": sx, "pair": pair, "offset": 0.0 if (pair + side_i) % 2 == 0 else 0.5,
				"spur": pair > 0, "spines": 0, "body_y": hip_h, "kind": "ant%s" % thick}
			legs.append(_build_leg(b, body, spec))
	var tmpl := b.commit()
	tmpl.rig = {"body": body, "head": head, "abdomen": abd, "mandibles": mands, "antennae": ants,
		"funiculi": funs, "legs": legs}
	return tmpl


## Mandible blade in pivot space: wide and flat, curving in to a sharp tip,
## teeth along the inner (masticatory) edge.
static func _mandible(sx: float, ml: float, soldier: bool) -> ArrayMesh:
	var spine := PackedVector3Array([Vector3.ZERO, Vector3(sx * 0.02, -0.004, -0.06) * ml,
			Vector3(sx * 0.005, -0.008, -0.12) * ml, Vector3(-sx * 0.045, -0.01, -0.165) * ml,
			Vector3(-sx * 0.075, -0.012, -0.175) * ml])
	var w := 1.15 if soldier else 1.0
	var parts := [[Kit.loft(spine, PackedFloat32Array([0.026, 0.03 * w, 0.026 * w, 0.016, 0.004]),
			PackedFloat32Array([0.016, 0.014, 0.012, 0.009, 0.003]), 8, 3, 0.7)]]
	var teeth := PackedVector3Array()
	var dirs := PackedVector3Array()
	var n := 5 if soldier else 4
	for i in n:
		var t := 0.35 + float(i) / n * 0.5
		var p := spine[1].lerp(spine[3], t)
		teeth.append(p + Vector3(-sx * 0.012, 0, 0))
		dirs.append(Vector3(-sx, 0, -0.35))
	parts.append([Kit.bristles(teeth, dirs, 0.028 * ml * (1.2 if soldier else 1.0), 0.008)])
	return Kit.merge(parts)


## Funiculus: ten bead segments sweeping forward and down, last three
## swollen into the club.
static func _funiculus(sx: float) -> ArrayMesh:
	var parts := []
	var p := Vector3.ZERO
	var dir := Vector3(sx * 0.2, 0.05, -1.0).normalized()
	for i in 10:
		var club := i >= 7
		var seg_len := 0.034 if club else 0.026
		var r := 0.013 if club else 0.0095
		var a := p
		dir = (dir + Vector3(0, -0.06, 0)).normalized()
		p = a + dir * seg_len
		parts.append([Kit.ellipsoid(Vector3(r, r, seg_len * 0.6), Callable(), 0.8, 5, 7),
			Transform3D(Basis.looking_at(-(p - a).normalized()), a.lerp(p, 0.5))])
	return Kit.merge(parts)


# --- spiders ---

static func spider(spec: Dictionary, team: Color) -> Node3D:
	var fighter: bool = spec.get("fighter", false)
	var ar: Vector3 = spec.get("abdomen", Vector3(0.26, 0.22, 0.32))
	var key := "spider|%s|%s" % [fighter, ar]
	var tmpl: Dictionary = _templates.get(key, {})
	if tmpl.is_empty():
		tmpl = _spider_template(fighter, ar)
		_templates[key] = tmpl
	var pal := SPIDER_PALETTE
	var mats := {
		"body": _chitin(pal.body, team, {"fuzz": 0.35, "fuzz_color": Color(0.7, 0.6, 0.5), "clearcoat": 0.45,
			"roughness": 0.5, "striae": 0.4, "striae_freq": 60.0, "pitting": 0.2}),
		"abdomen": _chitin(pal.abdomen, team, {"fuzz": 0.75, "fuzz_color": Color(0.75, 0.62, 0.5), "clearcoat": 0.2,
			"roughness": 0.7, "mottling": 0.25, "mottle_scale": 10.0, "pitting": 0.0, "team_plate_mix": 0.9}),
		"leg": _chitin(pal.leg, team, {"fuzz": 0.5, "fuzz_color": Color(0.7, 0.6, 0.5), "band_freq": 4.0,
			"band_axis": Vector3(1, 0, 0), "band_strength": 0.45, "band_color": pal.band, "roughness": 0.55,
			"clearcoat": 0.25, "pitting": 0.0, "translucency": 0.25}),
		"dark": _chitin(pal.fang, team, {"roughness": 0.15, "clearcoat": 1.0, "pitting": 0.0}),
		"bristle": _chitin(Color(0.08, 0.06, 0.05), team, {"roughness": 0.4, "pitting": 0.0, "rim": 0.5,
			"rim_tint": 0.8, "translucency": 0.5}),
		"eye": _eye(team, 0.9),
	}
	var root := _instance(spec, tmpl, mats)
	var rig := root as Rig
	rig.stride = 0.6
	rig.step_height = 0.1
	rig.full_walk_speed = 0.55
	rig.bob_amp = 0.012
	rig.melee_style = "fang"
	rig.ranged_style = "spit"
	rig.default_kind = "melee"
	rig.mandible_open = 0.35
	rig.finalize()
	return root


static func _spider_template(fighter: bool, ar: Vector3) -> Dictionary:
	var b := SkinB.new()
	var hip_h := 0.22
	var fs := 1.4 if fighter else 1.0
	var body := b.bone("Body", 0, Transform3D(Basis.IDENTITY, Vector3(0, hip_h, 0)))
	# Prosoma (cephalothorax): flat, raised at the head end, rounded margin.
	b.add(body, _cached("sp_prosoma_%s" % fighter, func() -> Mesh: return Kit.loft(
			PackedVector3Array([Vector3(0, 0.0, 0.17), Vector3(0, 0.01, 0.12), Vector3(0, 0.02, 0.04),
				Vector3(0, 0.03, -0.04), Vector3(0, 0.04, -0.11), Vector3(0, 0.035, -0.16), Vector3(0, 0.02, -0.19)]),
			PackedFloat32Array([0.04, 0.13, 0.17, 0.17, 0.14, 0.1, 0.04]),
			PackedFloat32Array([0.03, 0.065, 0.08, 0.085, 0.085, 0.07, 0.03]), 18, 4)), "body")
	# Sternum and coxae ring underneath so the leg roots are covered.
	b.add(body, _cached("sp_sternum", func() -> Mesh: return Kit.ellipsoid(Vector3(0.1, 0.035, 0.13), Callable(), 0.5, 8, 12)),
			"body", Transform3D(Basis.IDENTITY, Vector3(0, -0.045, 0.0)))

	# Opisthosoma: big, soft, hairy; team-coloured folium (chevron pattern).
	var abd := b.bone("Abdomen", body, Transform3D(Basis(Vector3.RIGHT, -0.22), Vector3(0, 0.03, 0.17)))
	var ac := Vector3(0, 0.05, ar.z * 0.95)
	var abd_mesh := _cached("sp_abd_%s" % ar, func() -> Mesh:
		var m := Kit.ellipsoid(ar, func(t: float) -> float: return 1.0 - 0.25 * pow(1.0 - t, 2.0), 0.55, 20, 22)
		return Kit.paint_plate(m, func(p: Vector3) -> float:
			var top := smoothstep(ar.y * 0.05, ar.y * 0.35, p.y)
			var u := p.z / ar.z * 0.5 + 0.5    # 0..1 along the abdomen
			var chev := fmod(u * 2.6 + absf(p.x) / ar.x * 1.1, 1.0)
			var band := smoothstep(0.0, 0.06, chev) * (1.0 - smoothstep(0.5, 0.58, chev))
			return top * band * smoothstep(0.08, 0.2, u) * (1.0 - smoothstep(0.9, 0.98, u))))
	b.add(abd, abd_mesh, "abdomen", Transform3D(Basis.IDENTITY, ac))
	b.add(abd, _cached("sp_pedicel", func() -> Mesh: return Kit.limb(0.08, 0.035, 0.04, 1.0, 8)), "body",
			Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(0, -0.01, -0.03)))
	# Long guard hairs over the abdomen.
	b.add(abd, _cached("sp_abd_hair_%s" % ar, func() -> Mesh:
		var roots := PackedVector3Array()
		var dirs := PackedVector3Array()
		var rng := RandomNumberGenerator.new()
		rng.seed = 3
		for i in 60:
			var n := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.3, 1), rng.randf_range(-1, 1)).normalized()
			roots.append(ac + n * ar * 0.97)
			dirs.append((n + Vector3(0, 0.2, 0.6)).normalized())
		return Kit.bristles(roots, dirs, 0.06, 0.005)), "bristle")
	# Spinnerets at the tip.
	b.add(abd, _cached("sp_spinnerets", func() -> Mesh:
		var parts := []
		for sx in [-1.0, 0.0, 1.0]:
			parts.append([Kit.limb(0.05, 0.016, 0.01, 1.0, 6), Transform3D(Basis(Vector3.UP, -PI * 0.5 + sx * 0.35) * Basis(Vector3.BACK, -0.4),
					Vector3(sx * 0.02, -0.02, 0))])
		return Kit.merge(parts)), "body", Transform3D(Basis.IDENTITY, ac + Vector3(0, -ar.y * 0.25, ar.z * 0.92)))

	# Head end: eight eyes on the front of the carapace, chelicerae with
	# fangs, pedipalps.
	var head := b.bone("Head", body, Transform3D(Basis.IDENTITY, Vector3(0, 0.03, -0.15)))
	# [x, y, z, radius]: AME (big front pair), ALE, PME, PLE.
	var eyes := [[0.028, 0.035, -0.045, 0.026], [0.07, 0.03, -0.03, 0.018], [0.03, 0.065, -0.015, 0.017],
		[0.075, 0.055, 0.01, 0.019]]
	for e in eyes:
		for sx in [-1.0, 1.0]:
			b.add(head, _cached("sp_eye_%s" % e[3], func() -> Mesh: return Kit.ellipsoid(Vector3.ONE * e[3], Callable(), 1.0, 8, 10)),
					"eye", Transform3D(Basis.IDENTITY, Vector3(sx * e[0], e[1], e[2])))
	var fangs: Array[int] = []
	var palps: Array[int] = []
	for sx in [-1.0, 1.0]:
		var piv := b.bone("Fang", head, Transform3D(Basis.IDENTITY, Vector3(sx * 0.038, -0.0, -0.05)))
		b.add(piv, _cached("sp_chel_%s_%s" % [fs, sx], func() -> Mesh:
			var parts := [[Kit.ellipsoid(Vector3(0.036, 0.055, 0.04) * fs, func(t: float) -> float: return 0.75 + 0.25 * t, 0.6, 10, 10),
				Transform3D(Basis(Vector3.RIGHT, -0.35), Vector3(0, -0.035, -0.02) * fs)]]
			# Fang: curved, folding inward under the chelicera.
			var path := Kit.smooth_path(PackedVector3Array([Vector3(0, -0.08, -0.035) * fs,
					Vector3(-sx * 0.015, -0.105, -0.045) * fs, Vector3(-sx * 0.04, -0.115, -0.02) * fs]),
					PackedFloat32Array([0.014 * fs, 0.01 * fs, 0.002]), 4)
			parts.append([Kit.tube(path[0], path[1], 7)])
			if fighter:
				# Rastellum: the trapdoor spider's digging rake of spines.
				parts.append([Kit.bristles(PackedVector3Array([Vector3(sx * 0.015, -0.06, -0.06) * fs, Vector3(-sx * 0.005, -0.065, -0.062) * fs,
						Vector3(sx * 0.005, -0.07, -0.06) * fs]), PackedVector3Array([Vector3(0, 0.2, -1), Vector3(0, 0.1, -1), Vector3(0, 0, -1)]), 0.03, 0.006)])
			return Kit.merge(parts)), "dark")
		fangs.append(piv)
		var palp := b.bone("Palp", head, Transform3D(Basis.IDENTITY, Vector3(sx * 0.07, -0.025, -0.04)))
		var path := Kit.smooth_path(PackedVector3Array([Vector3.ZERO, Vector3(sx * 0.04, 0.05, -0.06),
				Vector3(sx * 0.055, 0.03, -0.13), Vector3(sx * 0.05, -0.05, -0.17)]),
				PackedFloat32Array([0.02, 0.019, 0.017, 0.019]), 3)
		b.add(palp, _cached("sp_palp_%s" % sx, func() -> Mesh: return Kit.tube(path[0], path[1], 7)), "leg")
		palps.append(palp)

	# Eight legs: knees high above the body, metatarsus angled steeply down.
	var yaws := [1.05, 0.38, -0.3, -0.95]
	var l1 := [0.4, 0.36, 0.33, 0.4]
	var l2 := [0.38, 0.33, 0.3, 0.37]
	var l3 := [0.3, 0.27, 0.25, 0.31]
	var thick := 1.25 if fighter else 0.95
	var legs := []
	for pair in 4:
		for side_i in 2:
			var sx := 1.0 if side_i == 0 else -1.0
			var yaw: float = yaws[pair] if sx > 0.0 else PI - yaws[pair]
			var hp := Vector3(cos(yaw) * 0.1, -0.02, -sin(yaw) * 0.12 + 0.0)
			var spec := {"hip": hp, "yaw": yaw, "coxa": Vector2(0.05, 0.015), "l1": l1[pair], "l2": l2[pair],
				"l3": l3[pair], "r": 0.022 * thick, "ta": 1.05, "reach": 0.62, "side": sx, "pair": pair,
				"offset": 0.0 if (pair + side_i) % 2 == 0 else 0.5, "spur": false, "spines": 3 if fighter else 2,
				"body_y": hip_h, "kind": "sp%s" % thick, "knee_cap": true}
			legs.append(_build_leg(b, body, spec))
	var tmpl := b.commit()
	tmpl.rig = {"body": body, "head": head, "abdomen": abd, "mandibles": fangs, "antennae": palps,
		"funiculi": [], "legs": legs}
	return tmpl


# --- legs ---

## Adds one leg chain (hip -> femur -> tibia -> tarsus bones) and its
## segment meshes; returns the rig's Leg description.
static func _build_leg(b: SkinB, body: int, s: Dictionary) -> Dictionary:
	var hip := b.bone("Leg", body, Transform3D(Basis(Vector3.UP, s.yaw), s.hip))
	var coxa: Vector2 = s.coxa
	var femur := b.bone("Femur", hip, Transform3D(Basis.IDENTITY, Vector3(coxa.x, coxa.y, 0)))
	var tibia := b.bone("Tibia", femur, Transform3D(Basis.IDENTITY, Vector3(s.l1, 0, 0)))
	var tarsus := b.bone("Tarsus", tibia, Transform3D(Basis.IDENTITY, Vector3(s.l2, 0, 0)))
	var r: float = s.r
	var k: String = "%s_%s_%s_%s" % [s.kind, s.l1, s.l2, s.l3]
	# Coxa + trochanter: the stubby joint segments at the body.
	b.add(hip, _cached("coxa_%s_%s" % [k, coxa], func() -> Mesh: return Kit.merge([
			[Kit.limb(coxa.length(), r * 1.5, r * 1.15, 1.1, 8), Transform3D(Basis(Vector3.BACK, coxa.angle()), Vector3.ZERO)],
			[Kit.ellipsoid(Vector3.ONE * r * 1.2, Callable(), 0.7, 6, 8), Transform3D(Basis.IDENTITY, Vector3(coxa.x, coxa.y, 0))]])),
			"leg")
	b.add(femur, _cached("femur_%s" % k, func() -> Mesh:
		var parts := [[Kit.limb(s.l1, r * 1.05, r * 0.85, 1.3, 9)]]
		if s.spines > 0:
			parts.append([_leg_spines(s.l1, r, s.spines, 1)])
		return Kit.merge(parts)), "leg")
	b.add(tibia, _cached("tibia_%s" % k, func() -> Mesh:
		var parts := [[Kit.limb(s.l2, r * 0.85, r * 0.8, 1.08, 9)]]
		if s.get("knee_cap", false):
			# Patella: the spider's extra knee segment.
			parts.append([Kit.ellipsoid(Vector3(r * 1.6, r * 1.05, r * 1.05), Callable(), 0.7, 6, 8),
				Transform3D(Basis.IDENTITY, Vector3(r * 1.2, 0, 0))])
		if s.spur:
			# Tibial spurs at the distal end (real ants groom with these).
			parts.append([Kit.bristles(PackedVector3Array([Vector3(s.l2 * 0.95, -r * 0.6, 0)]),
					PackedVector3Array([Vector3(0.6, -0.8, 0)]), r * 2.2, r * 0.45)])
		if s.spines > 0:
			parts.append([_leg_spines(s.l2, r * 0.85, s.spines, 2)])
		return Kit.merge(parts)), "leg")
	b.add(tarsus, _cached("tarsus_%s" % k, func() -> Mesh: return _tarsus(s.l3, r * 0.7, s.spines > 0)), "leg")
	var reach: float = coxa.x + (s.l1 + s.l2 + s.l3) * s.reach
	var hip_model: Vector3 = s.hip + Vector3(0, s.body_y, 0)
	var dir := Vector3(cos(s.yaw), 0, -sin(s.yaw))
	var rest := Vector3(hip_model.x, 0, hip_model.z) + dir * reach
	return {"hip": hip, "femur": femur, "tibia": tibia, "tarsus": tarsus, "hip_pos": s.hip,
		"coxa": coxa, "l1": s.l1, "l2": s.l2, "l3": s.l3, "ta": s.ta, "rest_foot": rest, "yaw": s.yaw,
		"side": s.side, "pair": s.pair, "offset": s.offset}


## Tarsus along +X: tarsomere beads (metatarsus first) ending in claws.
static func _tarsus(length: float, r: float, spider_foot: bool) -> ArrayMesh:
	var parts := []
	var segs := [0.38, 0.18, 0.15, 0.13, 0.16] if not spider_foot else [0.6, 0.4]
	var x := 0.0
	for i in segs.size():
		var l: float = segs[i] * length
		var rr := r * lerpf(1.0, 0.65, float(i) / segs.size())
		parts.append([Kit.limb(l, rr, rr * 0.8, 1.05, 7, 0.75), Transform3D(Basis.IDENTITY, Vector3(x, 0, 0))])
		x += l
	for sz in [-1.0, 1.0]:
		var path := Kit.smooth_path(PackedVector3Array([Vector3(x - 0.004, 0, 0), Vector3(x + r * 0.8, -r * 0.3, sz * r * 0.5),
				Vector3(x + r * 1.1, -r * 1.2, sz * r * 0.6)]), PackedFloat32Array([r * 0.45, r * 0.3, r * 0.05]), 3)
		parts.append([Kit.tube(path[0], path[1], 5, 0.8)])
	if spider_foot:
		parts.append([_leg_spines(length, r, 2, 3)])
	return Kit.merge(parts)


## Macrosetae: stiff spines along a leg segment, pointing out and toward the tip.
static func _leg_spines(length: float, r: float, rows: int, seed: int) -> ArrayMesh:
	var roots := PackedVector3Array()
	var dirs := PackedVector3Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for i in rows * 3:
		var t := 0.15 + float(i) / (rows * 3) * 0.75
		var a := rng.randf_range(-PI, PI)
		var n := Vector3(0, cos(a), sin(a))
		roots.append(Vector3(t * length, 0, 0) + n * r * 0.9)
		dirs.append((n + Vector3(1.4, 0, 0)).normalized())
	return Kit.bristles(roots, dirs, r * 2.4, r * 0.22)


# --- shared ---

## Creates the rig root, skeleton and skinned mesh from a cached template.
static func _instance(spec: Dictionary, tmpl: Dictionary, mats: Dictionary) -> Node3D:
	var root: Node3D = Rig.new()
	root.name = String(spec.get("key", "Insect")).to_pascal_case()
	root.scale = Vector3.ONE * float(spec.get("scale", 1.0))
	var rig := root as Rig
	rig.mesh = SkinB.instance(tmpl, root, mats)
	rig.skeleton = rig.mesh.get_parent() as Skeleton3D
	rig.set_meta("template", tmpl)
	apply_rig(rig, tmpl.rig)
	return root


static func apply_rig(rig: Rig, r: Dictionary) -> void:
	rig.body = r.body
	rig.head = r.get("head", -1)
	rig.abdomen = r.get("abdomen", -1)
	for m: int in r.get("mandibles", []):
		rig.mandibles.append(m)
	for a: int in r.get("antennae", []):
		rig.antennae.append(a)
	for f: int in r.get("funiculi", []):
		rig.funiculi.append(f)
	for w: Dictionary in r.get("wings", []):
		rig.wings.append(w)
	for d: Dictionary in r.legs:
		var leg := Rig.Leg.new()
		leg.hip = d.hip
		leg.femur = d.femur
		leg.tibia = d.tibia
		leg.tarsus = d.tarsus
		leg.hip_pos = d.hip_pos
		leg.coxa = d.coxa
		leg.l1 = d.l1
		leg.l2 = d.l2
		leg.l3 = d.l3
		leg.tarsus_angle = d.ta
		leg.rest_foot = d.rest_foot
		leg.rest_yaw = d.yaw
		leg.side = d.side
		leg.pair = d.pair
		leg.offset = d.offset
		rig.legs.append(leg)


static func _cached(key: String, make: Callable) -> Mesh:
	if not _meshes.has(key):
		_meshes[key] = make.call()
	return _meshes[key]


## Kept for the flyer builder and older callers: plain node parts.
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
	return _cached(key, make)


## Closed ring around an elliptical cross-section (bee collar).
static func _ring_mesh(rx: float, ry: float, r: float) -> ArrayMesh:
	var pts := PackedVector3Array()
	var rs := PackedFloat32Array()
	for i in 25:
		var a := float(i) / 24 * TAU
		pts.append(Vector3(cos(a) * rx, sin(a) * ry, 0))
		rs.append(r)
	return Kit.tube(pts, rs, 6, 0.8, false, false)
