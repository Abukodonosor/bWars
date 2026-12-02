## Shape keys and the template (skinned body) builder for ant_anatomy.gd.
extends RefCounted

const Kit := preload("res://scripts/models/mesh_kit.gd")
const Mat := preload("res://scripts/models/chitin_materials.gd")
const Rig := preload("res://scripts/models/insect_rig.gd")
const SkinB := preload("res://scripts/models/skin_builder.gd")
const I := preload("res://scripts/models/insect_builder.gd")
const Alien := preload("res://scripts/models/alien_parts.gd")

## Faction metal palettes live in faction_palettes.gd; tier finish in
## tier_finish.gd (T1 dull bronze, T2 polished plates, T3 chrome and runes).
const FP := preload("res://scripts/models/faction_palettes.gd")
const T := preload("res://scripts/models/tier_finish.gd")
const GOLD := Color(0.85, 0.63, 0.22)

## Keys that change geometry (scale and naming do not).
const SHAPE_KEYS := ["head", "head_shape", "mandible", "jaws", "thorax", "thorax_len", "gaster", "gaster_style",
	"glow", "legs", "leg_thick", "antenna", "spikes", "spike_len", "tier", "wings", "crown", "egg_sac", "stance",
	"head_pitch", "species", "eyes", "head_horns", "leg_spines", "role_sac", "tank"]


static func _template(sp: Dictionary) -> Dictionary:
	var b := SkinB.new()
	var tier: int = sp.get("tier", 1)
	var hr: Vector3 = sp.get("head", Vector3(0.16, 0.12, 0.15))
	var gr: Vector3 = sp.get("gaster", Vector3(0.21, 0.18, 0.27))
	var tw: float = sp.get("thorax", 1.0)
	var tl: float = sp.get("thorax_len", 1.0)
	var legs_f: float = sp.get("legs", 1.0)
	var hip_h: float = float(sp.get("stance", 0.3)) * lerpf(1.0, legs_f, 0.6)
	var body := b.bone("Body", 0, Transform3D(Basis.IDENTITY, Vector3(0, hip_h, 0)))
	var k := I.shape_key(sp, SHAPE_KEYS)

	# Mesosoma: pronotum hump, mesonotum dip, propodeum.
	var spine := PackedVector3Array([Vector3(0, -0.02, -0.25), Vector3(0, 0.01, -0.21), Vector3(0, 0.04, -0.13),
		Vector3(0, 0.035, -0.05), Vector3(0, 0.0, 0.03), Vector3(0, 0.02, 0.1), Vector3(0, 0.01, 0.17),
		Vector3(0, -0.02, 0.21)])
	for i in spine.size():
		spine[i].z *= tl
	var rx := PackedFloat32Array([0.035, 0.075, 0.1, 0.09, 0.06, 0.07, 0.065, 0.03])
	var ry := PackedFloat32Array([0.035, 0.07, 0.095, 0.08, 0.055, 0.065, 0.06, 0.03])
	for i in rx.size():
		rx[i] *= tw
		ry[i] *= lerpf(1.0, tw, 0.6)
	b.add(body, I._cached("ameso|" + k, func() -> Mesh:
		return Kit.paint_plate(Kit.loft(spine, rx, ry, 18, 4), func(p: Vector3) -> float:
			return smoothstep(0.03, 0.07, p.y) * (1.0 - smoothstep(-0.07 * tl, -0.03 * tl, p.z)) * smoothstep(-0.22 * tl, -0.17 * tl, p.z))),
			"body")
	var spikes: int = sp.get("spikes", 0)
	if spikes > 0 or tier >= 3:
		var n := maxi(spikes, 2 if tier >= 3 else 0)
		var sl: float = maxf(float(sp.get("spike_len", 0.1)), 0.08)
		b.add(body, I._cached("aspikes|%d|%s|%s|%s" % [n, sl, tw, tl], func() -> Mesh:
			var roots := PackedVector3Array()
			var dirs := PackedVector3Array()
			for i in n:
				var z := lerpf(0.14, -0.14, float(i) / maxi(n - 1, 1)) * tl
				for sx in [-1.0, 1.0]:
					roots.append(Vector3(sx * 0.04 * tw, 0.07, z))
					dirs.append(Vector3(sx * 0.45, 1.0, 0.35))
			return Kit.bristles(roots, dirs, sl, 0.02 * tw)), "dark")
	b.add(body, I._cached("apetiole", func() -> Mesh: return Kit.merge([
			[Kit.limb(0.09, 0.022, 0.02, 1.0, 8), Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(0, -0.01, 0.2))],
			[Kit.ellipsoid(Vector3(0.042, 0.06, 0.028), Callable(), 0.6, 8, 10), Transform3D(Basis(Vector3.RIGHT, 0.2), Vector3(0, 0.03, 0.25))]])),
			"body", Transform3D(Basis.IDENTITY, Vector3(0, 0, (tl - 1.0) * 0.2)))
	if tier >= 2:
		_armor_thorax(b, body, k, tw, tl, tier)
	match sp.get("wings", "none"):
		"stubs":
			b.set_meta("wing_spec", {"length": 0.16, "width": 0.07, "yaw": 0.9, "lift": 0.35, "at": Vector3(0, 0.07, -0.02) + Vector3(0, 0, 0)})
		"folded":
			b.set_meta("wing_spec", {"length": 0.62, "width": 0.17, "yaw": 0.25, "lift": 0.12, "at": Vector3(0, 0.08, -0.02)})

	# Gaster.
	var style: String = sp.get("gaster_style", "plain")
	var abd := b.bone("Abdomen", body, Transform3D(Basis(Vector3.RIGHT, 0.18 if style != "physogastric" else 0.05),
			Vector3(0, 0.0, 0.29 * tl)))
	var gaster := I._cached("agaster|%s|%s" % [gr, style], func() -> Mesh:
		var segs := 4.0 if style != "physogastric" else 6.0
		var m := Kit.ellipsoid(gr, func(t: float) -> float:
			var shingle := 0.94 + 0.06 * smoothstep(0.0, 1.0, fmod(t * segs + 0.15, 1.0))
			var tip := 1.0 - 0.3 * pow(1.0 - t, 3.0)
			if style == "stinger":
				tip = 1.0 - 0.55 * pow(1.0 - t, 1.6)
			return tip * shingle, 0.5, 32, 18)
		return Kit.paint_plate(m, func(p: Vector3) -> float:
			return smoothstep(0.0, gr.y * 0.35, p.y) * smoothstep(gr.z * 0.3, gr.z * 0.45, p.z) * (1.0 - smoothstep(gr.z * 0.62, gr.z * 0.75, p.z))))
	b.add(abd, gaster, "gaster", Transform3D(Basis.IDENTITY, Vector3(0, 0.02, gr.z * 0.95)))
	if style == "physogastric":
		# Distended queen: the tergites float as separate dark plates on the
		# pale stretched membrane.
		for i in 5:
			var z := gr.z * (0.35 + i * 0.32)
			b.add(abd, I._cached("aphyso_plate|%s|%d" % [gr, i], func() -> Mesh:
				var s := sin((0.35 + i * 0.32) / 2.0 * PI)
				return Kit.ellipsoid(Vector3(gr.x * 0.8 * s, gr.y * 0.22, gr.z * 0.14), Callable(), 0.7, 10, 12)),
				"armor" if i % 2 == 0 else "body", Transform3D(Basis.IDENTITY, Vector3(0, 0.02 + gr.y * 0.86 * sin((0.35 + i * 0.32) / 2.0 * PI), z)))
	elif style == "stinger":
		b.add(abd, I._cached("asting|%s" % gr, func() -> Mesh: return Kit.tube(PackedVector3Array([Vector3.ZERO,
				Vector3(0, -0.01, 0.07), Vector3(0, -0.03, 0.14)]), PackedFloat32Array([0.02, 0.01, 0.002]), 6)), "dark",
				Transform3D(Basis.IDENTITY, Vector3(0, -0.01, gr.z * 1.9)))
	elif style == "sac":
		# Visible venom/acid reservoir veins.
		b.add(abd, I._cached("asac_veins|%s" % gr, func() -> Mesh:
			var parts := []
			for i in 5:
				var a := -0.9 + i * 0.45
				var path := Kit.smooth_path(PackedVector3Array([Vector3(sin(a) * gr.x * 0.5, cos(a) * gr.y * 0.55, gr.z * 0.25),
						Vector3(sin(a) * gr.x * 0.98, cos(a) * gr.y * 0.95, gr.z * 0.95), Vector3(sin(a) * gr.x * 0.6, cos(a) * gr.y * 0.6, gr.z * 1.75)]),
						PackedFloat32Array([0.008, 0.012, 0.006]), 5)
				parts.append([Kit.tube(path[0], path[1], 4, 0.9)])
			return Kit.merge(parts)), "dark", Transform3D(Basis.IDENTITY, Vector3(0, 0.02, 0.0)))
	if tier >= 2 and style != "physogastric":
		_armor_gaster(b, abd, gr, tier)
	if sp.get("egg_sac", false):
		b.add(abd, I._cached("aeggs|%s" % gr, func() -> Mesh:
			var parts := []
			var rng := RandomNumberGenerator.new()
			rng.seed = 9
			for i in 9:
				var p := Vector3(rng.randf_range(-1, 1) * gr.x * 0.35, -gr.y * 0.35 + rng.randf() * 0.05, gr.z * 1.85 + rng.randf() * 0.1)
				parts.append([Kit.ellipsoid(Vector3(0.035, 0.035, 0.05), Callable(), 0.9, 6, 8), Transform3D(Basis.IDENTITY, p)])
			return Kit.merge(parts)), "egg")

	# Head.
	var head := b.bone("Head", body, Transform3D(Basis(Vector3.RIGHT, float(sp.get("head_pitch", -0.08))),
			Vector3(0, 0.05, -0.25 * tl)))
	var hc := Vector3(0, 0.0, -hr.z * 0.95)
	var shape: String = sp.get("head_shape", "heart")
	b.add(head, I._cached("ahead|%s|%s|%d" % [hr, shape, tier], func() -> Mesh:
		var prof := func(t: float) -> float: return 0.86 + 0.14 * sin(t * PI)
		if shape == "square":
			prof = func(t: float) -> float: return 0.97 + 0.03 * sin(t * PI)
		var parts := [[Kit.ellipsoid(hr, prof, 0.55, 16, 20), Transform3D(Basis.IDENTITY, hc)]]
		if shape != "round":
			var lobe := 0.5 if shape == "heart" else 0.62
			for sx in [-1.0, 1.0]:
				parts.append([Kit.ellipsoid(Vector3(hr.x * lobe, hr.y * 0.8, hr.z * lobe), Callable(), 0.55, 10, 12),
					Transform3D(Basis.IDENTITY, hc + Vector3(sx * hr.x * 0.42, -hr.y * 0.1, hr.z * 0.38))])
		parts.append([Kit.ellipsoid(Vector3(hr.x * 0.5, hr.y * 0.32, hr.z * 0.25), Callable(), 0.6, 8, 10),
			Transform3D(Basis.IDENTITY, hc + Vector3(0, -hr.y * 0.3, -hr.z * 0.85))])
		var m := Kit.merge(parts)
		if tier < 2:
			return m
		# Crown of the head in team armour.
		return Kit.paint_plate(m, func(p: Vector3) -> float: return smoothstep(hr.y * 0.4, hr.y * 0.75, p.y - hc.y))), "head")
	if tier >= 3 or sp.get("crown", false):
		_crown(b, head, hc, hr, sp.get("crown", false))
	if sp.get("head_horns", false):
		b.add(head, I._cached("ahorns|%s" % hr, func() -> Mesh:
			var parts := []
			for sx in [-1.0, 1.0]:
				var base := hc + Vector3(sx * hr.x * 0.55, hr.y * 0.55, hr.z * 0.35)
				var path := Kit.smooth_path(PackedVector3Array([base, base + Vector3(sx * 0.05, 0.07, 0.06), base + Vector3(sx * 0.09, 0.1, 0.16)]),
						PackedFloat32Array([0.022, 0.014, 0.002]), 4)
				parts.append([Kit.tube(path[0], path[1], 6, 0.7, false, true)])
			return Kit.merge(parts)), "dark")
	var eyes: float = sp.get("eyes", 1.0)
	var eye := I._cached("aeye|%s|%s" % [hr, eyes], func() -> Mesh: return Kit.ellipsoid(
			Vector3(hr.x * 0.2, hr.y * 0.32, hr.z * 0.3) * eyes, Callable(), 0.9, 10, 12))
	for sx in [-1.0, 1.0]:
		b.add(head, eye, "eye", Transform3D(Basis(Vector3.UP, sx * 0.35), hc + Vector3(sx * hr.x * 0.88, hr.y * 0.18, -hr.z * 0.2)))
	var ml: float = sp.get("mandible", 1.0)
	var jaws: String = sp.get("jaws", "blade")
	var mands: Array[int] = []
	for sx in [-1.0, 1.0]:
		var piv := b.bone("Mandible", head, Transform3D(Basis.IDENTITY, hc + Vector3(sx * hr.x * 0.45, -hr.y * 0.42, -hr.z * 0.78)))
		b.add(piv, I._cached("amand|%s|%s|%s" % [ml, sx, jaws], func() -> Mesh: return _mandible(sx, ml, jaws)), "dark")
		mands.append(piv)
	var ants: Array[int] = []
	var funs: Array[int] = []
	var al: float = sp.get("antenna", 1.0)
	for sx in [-1.0, 1.0]:
		var socket := hc + Vector3(sx * hr.x * 0.25, hr.y * 0.4, -hr.z * 0.72)
		var scape := b.bone("Antenna", head, Transform3D(Basis.IDENTITY, socket))
		var sdir := Vector3(sx * 0.45, 0.6, 0.55).normalized()
		var slen := 0.2 * al
		b.add(scape, I._cached("ascape|%s|%s" % [sx, al], func() -> Mesh: return Kit.tube(
				PackedVector3Array([Vector3.ZERO, sdir * slen * 0.5, sdir * slen]), PackedFloat32Array([0.013, 0.012, 0.016]), 7)), "leg")
		var fun := b.bone("Funiculus", scape, Transform3D(Basis.IDENTITY, sdir * slen))
		b.add(fun, I._cached("afunic|%s|%s" % [sx, al], func() -> Mesh: return I._funiculus(sx, al)), "leg")
		ants.append(scape)
		funs.append(fun)

	# Legs.
	var hips := [Vector3(0, -0.05, -0.15 * tl), Vector3(0, -0.045, -0.02 * tl), Vector3(0, -0.04, 0.08 * tl)]
	var yaws := [0.8, -0.05, -0.72]
	var l1 := [0.24, 0.26, 0.31]
	var l2 := [0.24, 0.27, 0.33]
	var l3 := [0.2, 0.22, 0.26]
	var thick: float = sp.get("leg_thick", 1.0)
	var legs := []
	for pair in 3:
		for side_i in 2:
			var sx := 1.0 if side_i == 0 else -1.0
			legs.append(I._build_leg(b, body, {"hip": hips[pair] + Vector3(sx * 0.055 * tw, 0, 0),
				"yaw": yaws[pair] if sx > 0.0 else PI - yaws[pair], "coxa": Vector2(0.05, -0.035),
				"l1": l1[pair] * legs_f, "l2": l2[pair] * legs_f, "l3": l3[pair] * legs_f, "r": 0.022 * thick,
				"ta": 0.45, "reach": 0.64, "side": sx, "pair": pair, "offset": 0.0 if (pair + side_i) % 2 == 0 else 0.5,
				"spur": pair > 0, "spines": maxi(2 if tier >= 3 else 0, int(sp.get("leg_spines", 0))), "body_y": hip_h, "kind": "ant%s|%s|%s" % [thick, legs_f, sp.get("leg_spines", 0)]}))
	Alien.ant(b, sp, body, head, abd, hc, hr, gr, tl)
	var tmpl := b.commit()
	tmpl.rig = {"body": body, "head": head, "abdomen": abd, "mandibles": mands, "antennae": ants, "funiculi": funs,
		"legs": legs}
	tmpl.wing_spec = b.get_meta("wing_spec", {})
	return tmpl


## Mandibles: "blade" (triangular, toothed), "sickle" (long, thin, curved:
## trap-jaw and major soldiers), "crusher" (short, broad, heavy teeth).
static func _mandible(sx: float, ml: float, jaws: String) -> ArrayMesh:
	var spine: PackedVector3Array
	var wid: PackedFloat32Array
	var teeth := 4
	match jaws:
		"sickle":
			spine = PackedVector3Array([Vector3.ZERO, Vector3(sx * 0.03, 0, -0.08) * ml, Vector3(sx * 0.02, 0, -0.17) * ml,
				Vector3(-sx * 0.04, 0, -0.24) * ml, Vector3(-sx * 0.1, 0, -0.26) * ml])
			wid = PackedFloat32Array([0.022, 0.02, 0.017, 0.012, 0.003])
			teeth = 2
		"crusher":
			spine = PackedVector3Array([Vector3.ZERO, Vector3(sx * 0.02, 0, -0.05) * ml, Vector3(0, 0, -0.1) * ml,
				Vector3(-sx * 0.05, 0, -0.13) * ml, Vector3(-sx * 0.08, 0, -0.135) * ml])
			wid = PackedFloat32Array([0.035, 0.042, 0.038, 0.025, 0.008])
			teeth = 6
		_:
			spine = PackedVector3Array([Vector3.ZERO, Vector3(sx * 0.02, -0.004, -0.06) * ml,
				Vector3(sx * 0.005, -0.008, -0.12) * ml, Vector3(-sx * 0.045, -0.01, -0.165) * ml,
				Vector3(-sx * 0.075, -0.012, -0.175) * ml])
			wid = PackedFloat32Array([0.026, 0.03, 0.026, 0.016, 0.004])
	var parts := [[Kit.loft(spine, wid, PackedFloat32Array([0.016, 0.014, 0.012, 0.009, 0.003]), 8, 3, 0.7)]]
	var roots := PackedVector3Array()
	var dirs := PackedVector3Array()
	for i in teeth:
		var t := 0.3 + float(i) / teeth * 0.55
		roots.append(spine[1].lerp(spine[3], t) + Vector3(-sx * 0.012, 0, 0))
		dirs.append(Vector3(-sx, 0, -0.35))
	parts.append([Kit.bristles(roots, dirs, 0.026 * ml * (1.4 if jaws == "crusher" else 1.0), 0.008)])
	return Kit.merge(parts)


## Tier armour on the thorax: a team-coloured pronotum shield (tier 2) plus
## gold-trimmed edges (tier 3).
static func _armor_thorax(b: SkinB, body: int, _k: String, tw: float, tl: float, tier: int) -> void:
	b.add(body, I._cached("aarm_pro|%s|%s" % [tw, tl], func() -> Mesh:
		var m := Kit.ellipsoid(Vector3(0.11 * tw, 0.06, 0.1 * tl), func(t: float) -> float: return 0.9 + 0.1 * sin(t * PI), 0.7, 12, 14)
		return Kit.paint_plate(m, func(p: Vector3) -> float: return 1.0 if p.y > -0.01 else 0.0)), "armor",
			Transform3D(Basis.IDENTITY, Vector3(0, 0.075, -0.13 * tl)))
	b.add(body, I._cached("aarm_meso|%s|%s" % [tw, tl], func() -> Mesh:
		var m := Kit.ellipsoid(Vector3(0.08 * tw, 0.045, 0.09 * tl), Callable(), 0.7, 10, 12)
		return Kit.paint_plate(m, func(p: Vector3) -> float: return 1.0 if p.y > -0.01 else 0.0)), "armor",
			Transform3D(Basis.IDENTITY, Vector3(0, 0.06, 0.11 * tl)))
	if tier >= 3:
		b.add(body, I._cached("atrim_pro|%s|%s" % [tw, tl], func() -> Mesh: return I._ring_mesh(0.11 * tw, 0.1 * tl, 0.012)),
				"trim", Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0.07, -0.13 * tl)))


static func _armor_gaster(b: SkinB, abd: int, gr: Vector3, tier: int) -> void:
	var bands := 2 if tier == 2 else 3
	for i in bands:
		var z := gr.z * (0.55 + i * 0.45)
		var s := sin((0.55 + i * 0.45) / 2.0 * PI)
		b.add(abd, I._cached("aarm_g|%s|%d" % [gr, i], func() -> Mesh:
			var m := Kit.ellipsoid(Vector3(gr.x * 1.02 * s, gr.y * 0.5, gr.z * 0.2), Callable(), 0.7, 10, 14)
			return Kit.paint_plate(m, func(p: Vector3) -> float: return 1.0 if p.y > 0.0 else 0.0)), "armor",
				Transform3D(Basis.IDENTITY, Vector3(0, 0.02 + gr.y * 0.52 * s, z)))
		if tier >= 3:
			b.add(abd, I._cached("atrim_g|%s|%d" % [gr, i], func() -> Mesh: return I._ring_mesh(gr.x * 1.03 * s, gr.y * 0.98 * s, 0.01)),
					"trim", Transform3D(Basis.IDENTITY, Vector3(0, 0.02, z - gr.z * 0.18)))


## Crown: upright plates around the back of the head (queens: tall, gold;
## tier 3 units: a short ridged crest).
static func _crown(b: SkinB, head: int, hc: Vector3, hr: Vector3, royal: bool) -> void:
	b.add(head, I._cached("acrown|%s|%s" % [hr, royal], func() -> Mesh:
		var parts := []
		var n := 7 if royal else 3
		for i in n:
			var a := lerpf(-1.2, 1.2, float(i) / (n - 1))
			var h := (0.16 if royal else 0.07) * (1.0 - absf(a) * 0.3)
			var base := hc + Vector3(sin(a) * hr.x * 0.6, hr.y * 0.75, cos(a) * hr.z * 0.45)
			parts.append([Kit.tube(PackedVector3Array([base, base + Vector3(sin(a) * 0.02, h * 0.6, 0.02), base + Vector3(sin(a) * 0.04, h, 0.04)]),
				PackedFloat32Array([0.022 if royal else 0.018, 0.014, 0.002]), 6)])
		return Kit.merge(parts)), "trim" if royal else "armor")
