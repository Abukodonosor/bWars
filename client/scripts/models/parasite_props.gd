## Parasite props and parts (docs/PARASITES.md) built by
## model_registry_parasites.gd: the Tick Nymph molt (a swollen grey-pink
## nymph inside a split translucent shed skin, eight folded legs, a slow
## breathing pulse and a blood seam), the Bile Leech's blood pool and bile
## slick, and the mosquito decoration (piercing proboscis, palps and a
## blood-swollen belly) passed to winged_anatomy as `deco`.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")
const Mat := preload("res://scripts/models/chitin_materials.gd")
const Prop := preload("res://scripts/models/prop_anim.gd")
const I := preload("res://scripts/models/insect_builder.gd")

const SKIN := Color(0.78, 0.62, 0.6)
const BLOOD := Color(0.5, 0.05, 0.06)
## kind -> [surface colour, glow colour, glossy].
const POOLS := {"blood": [Color(0.32, 0.03, 0.04), Color(0.9, 0.08, 0.06), true],
	"bile": [Color(0.42, 0.48, 0.1), Color(0.8, 1.0, 0.25), false]}


static func _root(name: String, size: float) -> Prop:
	var r := Prop.new()
	r.name = name
	r.scale = Vector3.ONE * size
	r.body = Node3D.new()
	r.body.name = "Body"
	r.add_child(r.body)
	return r


## The molting nymph: stationary, so a prop like the termite pupae.
static func nymph(team: Color, size := 1.0) -> Node3D:
	var r := _root("ParasiteTickNymph", size)
	var b := r.body
	var shed := Mat.matte(Color(0.86, 0.8, 0.7), {"translucency": 0.85, "roughness": 0.4, "clearcoat": 0.8,
		"mottling": 0.3, "mottle_scale": 14.0, "rim": 0.5})
	var skin := Mat.chitin(SKIN, team, 0.35, {"metallic": 0.6, "roughness": 0.3, "clearcoat": 1.0, "translucency": 0.5,
		"band_freq": 12.0, "band_axis": Vector3(0, 0, 1), "band_strength": 0.3, "band_color": SKIN.darkened(0.4)})
	var chitin := Mat.chitin(Color(0.12, 0.08, 0.07), team, 0.0, {"metallic": 0.9, "roughness": 0.25, "clearcoat": 1.0})
	# The old skin split open like a husk, cupping the nymph.
	B.part(b, B.mesh("pp_husk", func(): return Kit.lathe(PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.55, 0.05),
			Vector2(0.62, 0.22), Vector2(0.5, 0.36)]), 14, 0.25, 11)), shed, Vector3.ZERO)
	var core := Node3D.new()
	core.position = Vector3(0, 0.34, 0)
	b.add_child(core)
	B.part(core, B.mesh("pp_nymph_body", func(): return Kit.ellipsoid(Vector3(0.42, 0.3, 0.5), Callable(), 0.6, 16, 18)),
			skin, Vector3.ZERO)
	B.part(core, B.mesh("pp_nymph_head", func(): return Kit.ellipsoid(Vector3(0.14, 0.1, 0.14), Callable(), 0.6, 10, 10)),
			chitin, Vector3(0, 0.02, -0.52))
	for i in 4:
		for sx in [-1.0, 1.0]:
			var z := -0.3 + i * 0.18
			B.part(core, B.mesh("pp_nymph_leg", func(): return Kit.tube(PackedVector3Array([Vector3.ZERO, Vector3(0.18, 0.05, 0),
					Vector3(0.26, -0.14, 0.04)]), PackedFloat32Array([0.035, 0.028, 0.01]), 6)), chitin,
					Vector3(sx * 0.32, -0.12, z), Basis(Vector3.UP, 0.0 if sx > 0.0 else PI))
	var seam := B.part(core, B.mesh("pp_nymph_seam", func(): return Kit.ellipsoid(Vector3(0.04, 0.03, 0.46))),
			B.glow(Color(1.0, 0.12, 0.1), 1.4), Vector3(0, 0.29, 0))
	B.part(core, B.mesh("pp_nymph_band", func(): return Kit.ellipsoid(Vector3(0.44, 0.04, 0.2))), B.team_plate(team),
			Vector3(0, 0.05, 0.1))
	r.add_motion(core, "pulse", 0.05, 0.5, 0.0)
	r.add_motion(seam, "pulse", 0.3, 1.1, 1.0)
	return r


## Flat pool (radius 2): blood is glossy and lit from inside, bile is a
## dull oily slick with yellow-green bubbles.
static func pool(kind: String, _team: Color, size := 1.0) -> Node3D:
	var p: Array = POOLS.get(kind, POOLS["blood"])
	var r := _root("ParasitePool_%s" % kind, size)
	var b := r.body
	var surf := Mat.matte(p[0], {"roughness": 0.08 if p[2] else 0.4, "clearcoat": 1.0, "mottling": 0.5, "mottle_scale": 5.0,
		"translucency": 0.5 if p[2] else 0.1, "emission_color": p[1], "fresnel_glow": 0.3 if p[2] else 0.1, "rim": 0.3})
	B.part(b, B.mesh("pp_pool_%s" % kind, func(): return Kit.lathe(PackedVector2Array([Vector2(2.0, 0), Vector2(1.8, 0.05),
			Vector2(1.0, 0.07), Vector2(0, 0.075)]), 26, 0.35, 41 if kind == "blood" else 53)), surf, Vector3.ZERO)
	for k in 8:
		var a := k * 2.1
		var d := 0.25 + k * 0.19
		var bub := B.part(b, B.mesh("pp_bub_%s" % kind, func(): return Kit.ellipsoid(Vector3(0.1, 0.07, 0.1))),
				B.glow(p[1], 0.5), Vector3(cos(a) * d, 0.07, sin(a) * d))
		r.add_motion(bub, "pulse", 0.25, 0.7, k)
	return r


## winged_anatomy deco: a long piercing proboscis with two palps, and a
## translucent blood-swollen belly that glows (the spec's "glow").
static func mosquito_deco(b: Object, bones: Dictionary, sp: Dictionary) -> void:
	var hr: Vector3 = bones.head_r
	var ab: Vector3 = bones.abd
	var pl: float = sp.get("proboscis", 0.35)
	b.add(bones.head, I._cached("pp_proboscis|%s|%s" % [hr, pl], func() -> Mesh:
		var parts := [[Kit.tube(PackedVector3Array([Vector3(0, -hr.y * 0.4, -hr.z * 1.4), Vector3(0, -hr.y * 1.2, -hr.z * 1.6 - pl * 0.5),
				Vector3(0, -hr.y * 2.4, -hr.z * 1.6 - pl)]), PackedFloat32Array([hr.x * 0.16, hr.x * 0.1, 0.002]), 6)]]
		for sx in [-1.0, 1.0]:
			parts.append([Kit.tube(PackedVector3Array([Vector3(sx * hr.x * 0.25, -hr.y * 0.4, -hr.z * 1.3),
					Vector3(sx * hr.x * 0.35, -hr.y * 0.9, -hr.z * 1.5 - pl * 0.3)]), PackedFloat32Array([hr.x * 0.09, hr.x * 0.06]), 5)])
		return Kit.merge(parts)), "dark")
	b.add(bones.abdomen, I._cached("pp_mosq_belly|%s" % ab, func() -> Mesh: return Kit.ellipsoid(Vector3(ab.x * 1.25, ab.y * 1.3,
			ab.z * 0.36), Callable(), 0.8, 12, 14)), "sac", Transform3D(Basis.IDENTITY, Vector3(0, -ab.y * 0.2, ab.z * 0.6)))
	if sp.get("scutum", false):
		# Blood Queen: a tick's armoured scutum over the thorax.
		var thx: Vector3 = bones.thorax
		b.add(bones.body, I._cached("pp_scutum|%s" % thx, func() -> Mesh: return Kit.ellipsoid(Vector3(thx.x * 1.2, thx.y * 0.45,
				thx.z * 1.1), Callable(), 0.6, 12, 14)), "armor", Transform3D(Basis.IDENTITY, Vector3(0, thx.y * 0.7, 0)))
