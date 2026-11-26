## Larva body plan (the Centipede Swarm's Symbiote Grubs, and any soft grub
## creep): a fat, wrinkled, C-curved body, a small hard head capsule with
## short mandibles, three pairs of stubby true legs under the thorax, and a
## living symbiont on its back (a pale fungus-worm scarf for workers, a big
## pulsing fungal bulb for the medic). Clearly NOT a centipede: no plates,
## few legs, soft and round.
##
## SPEC keys: length, girth (Vector2 rx, ry), curl (radians the tail tucks
## under), colors {body, head, leg}, symbiont ("scarf" | "bulb" | ""),
## tendrils (bool), glow (Color), scale, attack_anim.
extends RefCounted

const Kit := preload("res://scripts/models/mesh_kit.gd")
const Mat := preload("res://scripts/models/chitin_materials.gd")
const Rig := preload("res://scripts/models/insect_rig.gd")
const SkinB := preload("res://scripts/models/skin_builder.gd")
const I := preload("res://scripts/models/insect_builder.gd")

const BIO := Color("5cffb0")
const PALETTE := {"body": Color(0.86, 0.8, 0.64), "head": Color(0.4, 0.22, 0.1), "leg": Color(0.6, 0.45, 0.28)}


static func build(spec: Dictionary, team: Color, deco := Callable()) -> Node3D:
	var key := "larva|%s" % spec.get("key", "")
	var tmpl: Dictionary = I._templates.get(key, {})
	if tmpl.is_empty():
		tmpl = _template(spec, deco)
		I._templates[key] = tmpl
	var pal := PALETTE.duplicate()
	pal.merge(spec.get("colors", {}), true)
	var glow: Color = spec.get("glow", BIO)
	var mats := {
		"body": I._chitin(pal.body, team, {"clearcoat": 0.6, "clearcoat_roughness": 0.3, "roughness": 0.45, "translucency": 0.7,
			"pitting": 0.0, "mottling": 0.2, "mottle_scale": 10.0, "band_freq": 26.0, "band_axis": Vector3(0, 0, 1),
			"band_strength": 0.25, "band_color": pal.body.darkened(0.5), "team_plate_mix": 0.8}),
		"head": I._chitin(pal.head, team, {"clearcoat": 1.0, "roughness": 0.25, "pitting": 0.3}),
		"leg": I._chitin(pal.leg, team, {"translucency": 0.4, "pitting": 0.0}),
		"dark": I._chitin(Color(0.05, 0.03, 0.02), team, {"roughness": 0.15, "clearcoat": 1.0}),
		"eye": I._eye(team, 0.8),
		"fungus": Mat.matte(Color(0.55, 0.72, 0.45), {"skinned": true, "translucency": 0.6, "mottling": 0.5, "mottle_scale": 30.0,
			"emission_color": glow, "fresnel_glow": 0.5, "rim": 0.5, "rim_tint": 0.9}),
		"glow": Mat.glow(glow, 1.8, {"skinned": true}),
		"sac": Mat.glow(glow, 0.9, {"skinned": true, "base_color": Color(0.2, 0.45, 0.3), "translucency": 0.9, "roughness": 0.1,
			"clearcoat": 1.0, "fresnel_glow": 1.5, "mottling": 0.3, "mottle_scale": 9.0}),
	}
	var root := I._instance(spec, tmpl, mats)
	var rig := root as Rig
	rig.stride = 0.22
	rig.step_height = 0.035
	rig.full_walk_speed = 0.4
	rig.bob_amp = 0.02
	rig.melee_style = "bite"
	rig.default_kind = "melee"
	rig.mandible_open = 0.5
	rig.attack_anim = str(spec.get("attack_anim", ""))
	rig.finalize()
	return root


static func _template(sp: Dictionary, deco: Callable) -> Dictionary:
	var length: float = sp.get("length", 0.62)
	var girth: Vector2 = sp.get("girth", Vector2(0.17, 0.15))
	var curl: float = sp.get("curl", 0.9)
	var hip_h := girth.y * 0.95 + 0.04
	var b := SkinB.new()
	var body := b.bone("Body", 0, Transform3D(Basis.IDENTITY, Vector3(0, hip_h, -length * 0.15)))
	# Thorax: three fat rings behind the head, on Body.
	var tx := PackedVector3Array()
	var trx := PackedFloat32Array()
	var tryy := PackedFloat32Array()
	for k in 7:
		var t := float(k) / 6.0
		tx.append(Vector3(0, girth.y * 0.1 * t, lerpf(-length * 0.22, length * 0.12, t)))
		var crease := 0.93 if k % 2 == 1 else 1.0
		trx.append(girth.x * lerpf(0.72, 0.95, t) * crease)
		tryy.append(girth.y * lerpf(0.7, 0.95, t) * crease)
	var thorax := Kit.loft(tx, trx, tryy, 14, 2, 0.6)
	# Team saddle on the back of the thorax.
	thorax = Kit.paint_plate(thorax, func(p: Vector3) -> float:
		return smoothstep(girth.y * 0.55, girth.y * 0.8, p.y) * (1.0 - smoothstep(length * 0.0, length * 0.1, absf(p.z + length * 0.05))))
	b.add(body, thorax, "body")
	# Abdomen: fat wrinkled rings curling down and under (the C shape).
	var abd := b.bone("Abdomen", body, Transform3D(Basis.IDENTITY, Vector3(0, 0, length * 0.12)))
	var ax := PackedVector3Array()
	var arx := PackedFloat32Array()
	var ary := PackedFloat32Array()
	var steps := 14
	for k in steps + 1:
		var t := float(k) / steps
		var ang := t * curl
		var rr := length * 0.55
		ax.append(Vector3(0, girth.y * 0.1 + (cos(ang) - 1.0) * rr * 0.5 + sin(t * PI) * girth.y * 0.15, sin(ang) * rr * 0.5 / maxf(curl, 0.01) * curl + t * length * 0.2))
		var crease := 0.9 if k % 2 == 1 else 1.0
		var fat := sin(lerpf(0.35, 1.0, t) * PI * 0.85 + 0.25)
		arx.append(girth.x * (0.6 + 0.45 * fat) * crease)
		ary.append(girth.y * (0.55 + 0.45 * fat) * crease)
	b.add(abd, Kit.loft(ax, arx, ary, 14, 2, 0.6), "body")
	# Spiracle dots along the sides.
	for k in range(2, steps, 2):
		for sx in [-1.0, 1.0]:
			b.add(abd, Kit.ellipsoid(Vector3.ONE * girth.x * 0.07, Callable(), 1.0, 4, 6), "head",
					Transform3D(Basis.IDENTITY, ax[k] + Vector3(sx * arx[k] * 0.95, 0, 0)))
	# Head capsule, mandibles, stub antennae, two small ocelli.
	var head := b.bone("Head", body, Transform3D(Basis(Vector3.RIGHT, 0.35), Vector3(0, -girth.y * 0.1, -length * 0.24)))
	var hr := Vector3(girth.x * 0.62, girth.y * 0.58, girth.x * 0.55)
	b.add(head, Kit.ellipsoid(hr, Callable(), 0.55, 10, 12), "head", Transform3D(Basis.IDENTITY, Vector3(0, 0, -hr.z * 0.7)))
	var mands: Array[int] = []
	var ants: Array[int] = []
	for sx in [-1.0, 1.0]:
		var m := b.bone("Mandible", head, Transform3D(Basis.IDENTITY, Vector3(sx * hr.x * 0.4, -hr.y * 0.5, -hr.z * 1.4)))
		b.add(m, Kit.tube(PackedVector3Array([Vector3.ZERO, Vector3(sx * hr.x * 0.1, -0.005, -hr.z * 0.45),
				Vector3(-sx * hr.x * 0.25, -0.01, -hr.z * 0.65)]), PackedFloat32Array([hr.x * 0.2, hr.x * 0.14, 0.003]), 6), "dark")
		mands.append(m)
		var a := b.bone("Antenna", head, Transform3D(Basis.IDENTITY, Vector3(sx * hr.x * 0.6, hr.y * 0.3, -hr.z * 1.2)))
		b.add(a, Kit.tube(PackedVector3Array([Vector3.ZERO, Vector3(sx * 0.02, 0.01, -0.04), Vector3(sx * 0.03, 0.0, -0.07)]),
				PackedFloat32Array([0.012, 0.009, 0.006]), 5), "leg")
		ants.append(a)
		b.add(head, Kit.ellipsoid(Vector3.ONE * hr.x * 0.13, Callable(), 1.0, 5, 6), "eye",
				Transform3D(Basis.IDENTITY, Vector3(sx * hr.x * 0.55, hr.y * 0.35, -hr.z * 1.3)))
	# Three pairs of stubby true legs.
	var legs := []
	var yaws := [0.6, 0.0, -0.55]
	for pair in 3:
		for side_i in 2:
			var sx := 1.0 if side_i == 0 else -1.0
			var hip := Vector3(sx * girth.x * 0.6, -girth.y * 0.55, -length * 0.18 + pair * length * 0.1)
			var l := 0.05 + girth.y * 0.25
			var s := {"hip": hip, "yaw": yaws[pair] if sx > 0.0 else PI - yaws[pair], "coxa": Vector2(0.015, -0.01),
				"l1": l, "l2": l * 0.9, "l3": l * 0.5, "r": 0.016, "ta": 0.5, "reach": 0.65, "side": sx, "pair": pair,
				"offset": 0.0 if (pair + side_i) % 2 == 0 else 0.5, "spur": false, "spines": 0, "body_y": hip_h,
				"kind": "larva%s" % l}
			var leg := I._build_leg(b, body, s)
			var hm := b.global_rest(body) * hip
			leg.rest_foot = Vector3(hm.x, 0, hm.z) + Vector3(cos(s.yaw), 0, -sin(s.yaw)) * (0.015 + (l * 2.4) * 0.65)
			legs.append(leg)
	# The symbiont.
	match str(sp.get("symbiont", "scarf")):
		"scarf":
			# A pale fungus-worm coiled over the back, glowing knots along it.
			var pts := PackedVector3Array()
			var rs := PackedFloat32Array()
			for k in 25:
				var t := float(k) / 24.0
				var a := t * TAU * 1.6 + 0.6
				pts.append(Vector3(sin(a) * girth.x * 1.02, girth.y * 0.25 + cos(a) * girth.y * 0.9, lerpf(-length * 0.16, length * 0.2, t)))
				rs.append(girth.x * (0.2 - 0.12 * t))
			b.add(body, Kit.tube(pts, rs, 7), "fungus")
			for k in [4, 10, 16, 21]:
				b.add(body, Kit.ellipsoid(Vector3.ONE * girth.x * 0.12, Callable(), 1.0, 5, 6), "glow",
						Transform3D(Basis.IDENTITY, pts[k] * 1.06))
		"bulb":
			# A big pulsing fungal bulb grown out of the back, gills below.
			b.add(abd, Kit.lathe(PackedVector2Array([Vector2(girth.x * 0.5, 0), Vector2(girth.x * 0.95, girth.y * 0.5),
					Vector2(girth.x * 1.0, girth.y * 1.1), Vector2(girth.x * 0.7, girth.y * 1.6), Vector2(0, girth.y * 1.8)]), 14, 0.05, 3),
					"sac", Transform3D(Basis.IDENTITY, Vector3(0, girth.y * 0.55, length * 0.02)))
			b.add(abd, Kit.lathe(PackedVector2Array([Vector2(girth.x * 1.1, girth.y * 0.45), Vector2(girth.x * 1.2, girth.y * 0.55),
					Vector2(girth.x * 0.5, girth.y * 0.7)]), 14, 0.15, 5), "fungus", Transform3D(Basis.IDENTITY, Vector3(0, girth.y * 0.55, length * 0.02)))
	if sp.get("tendrils", false):
		# Two thin sap-dripping tendrils reaching forward over the head.
		for sx in [-1.0, 1.0]:
			var path := Kit.smooth_path(PackedVector3Array([Vector3(sx * girth.x * 0.4, girth.y * 0.7, 0), Vector3(sx * girth.x * 0.6, girth.y * 1.1, -length * 0.25),
					Vector3(sx * girth.x * 0.5, girth.y * 0.6, -length * 0.5), Vector3(sx * girth.x * 0.4, girth.y * 0.1, -length * 0.6)]),
					PackedFloat32Array([0.022, 0.016, 0.011, 0.006]), 4)
			b.add(body, Kit.tube(path[0], path[1], 6), "fungus")
			b.add(body, Kit.ellipsoid(Vector3(0.018, 0.026, 0.018), Callable(), 1.0, 6, 6), "glow",
					Transform3D(Basis.IDENTITY, path[0][path[0].size() - 1] + Vector3(0, -0.03, 0)))
	if deco.is_valid():
		deco.call(b, {"body": body, "head": head, "abdomen": abd}, sp)
	var tmpl := b.commit()
	tmpl.rig = {"body": body, "head": head, "abdomen": abd, "mandibles": mands, "antennae": ants, "funiculi": [], "legs": legs}
	return tmpl
