## Hexapod parasite body plan (docs/PARASITES.md): fleas, lice and bed bugs.
## One fused oval body (thorax + abdomen) whose radii make the species:
## fleas are laterally flat and tall with huge spring hind legs, lice are
## dorsally flat pale translucent ovals with hooked claws, bed bugs are flat
## rust-red discs. Small head with a piercing beak, short antennae, six legs.
## Alien metal finish per tier (tier_finish.gd) and the alien role sacs.
##
## SPEC keys: body (Vector3 radii x, y, z), head (Vector3 radii), legs
## ([front, mid, hind] length factors), leg_len, hind_thick, claw (hook size),
## beak (proboscis length), segs (abdomen rings), translucent (0..1), blood
## (dorsal blood window glow, 0..1), mask (plague-doctor beak mask), crown,
## spikes, role_sac, palette {body, head, leg, glow}, tier, scale, attack_anim.
extends RefCounted

const Kit := preload("res://scripts/models/mesh_kit.gd")
const Mat := preload("res://scripts/models/chitin_materials.gd")
const Rig := preload("res://scripts/models/insect_rig.gd")
const SkinB := preload("res://scripts/models/skin_builder.gd")
const I := preload("res://scripts/models/insect_builder.gd")
const Alien := preload("res://scripts/models/alien_parts.gd")
const T := preload("res://scripts/models/tier_finish.gd")

const PALETTE := {"body": Color(0.62, 0.22, 0.18), "head": Color(0.16, 0.1, 0.09), "leg": Color(0.2, 0.12, 0.1),
	"glow": Color(1.0, 0.18, 0.12)}
const BILE := Color(0.72, 0.85, 0.25)
const SHAPE_KEYS := ["body", "head", "legs", "leg_len", "hind_thick", "claw", "beak", "segs", "blood", "mask", "crown",
	"spikes", "role_sac", "tier", "stance"]


static func build(spec: Dictionary, team: Color) -> Node3D:
	var key := "parasite|" + I.shape_key(spec, SHAPE_KEYS)
	var tmpl: Dictionary = I._templates.get(key, {})
	if tmpl.is_empty():
		tmpl = _template(spec)
		I._templates[key] = tmpl
	var pal := PALETTE.duplicate()
	pal.merge(spec.get("palette", {}), true)
	var tier := T.tier_of(spec)
	var plate := T.plate(tier, pal.glow, true)
	var tl: float = spec.get("translucent", 0.2)
	var mats := {
		"body": I._chitin(pal.body, team, T.mix({"translucency": tl, "mottling": 0.25, "mottle_scale": 9.0, "pitting": 0.1,
			"band_freq": float(spec.get("segs", 6)) * 2.0, "band_axis": Vector3(0, 0, 1), "band_strength": 0.3,
			"band_color": pal.body.darkened(0.45), "team_plate_mix": 0.85}, plate)),
		"head": I._chitin(pal.head, team, T.mix({"pitting": 0.2}, plate)),
		"armor": I._chitin(pal.head.lerp(pal.body, 0.35), team, T.mix({"team_plate_mix": 0.9}, plate)),
		"leg": I._chitin(pal.leg, team, T.mix({"translucency": tl * 0.6, "pitting": 0.0}, T.joint())),
		"dark": I._chitin(Color(0.05, 0.03, 0.03), team, {"roughness": 0.15, "clearcoat": 1.0, "pitting": 0.0}),
		"trim": I._chitin(Color(0.85, 0.63, 0.22), team, T.mix({"pitting": 0.0, "team_plate_mix": 0.0}, plate)),
		"eye": I._eye(team, 0.9 * T.GLOW_GAIN[tier], T.pulse(tier)),
		"sac": Mat.glow(pal.glow, 0.9 * T.GLOW_GAIN[tier], {"skinned": true, "base_color": pal.glow.darkened(0.55),
			"translucency": 0.9, "fresnel_glow": 1.4, "clearcoat": 1.0, "roughness": 0.1, "glow_pulse": T.PULSE[tier]}),
		"mask": Mat.matte(Color(0.88, 0.84, 0.74), {"skinned": true, "roughness": 0.35, "clearcoat": 0.6, "rim": 0.4}),
	}
	mats.merge(Alien.mats(team, str(spec.get("role_sac", ""))), true)
	var root := I._instance(spec, tmpl, mats)
	var rig := root as Rig
	var lf: Array = spec.get("legs", [1.0, 1.0, 1.0])
	var reach: float = float(spec.get("leg_len", 0.16)) * (float(lf[0]) + float(lf[2])) * 2.0
	rig.stride = 0.5 * reach
	rig.step_height = 0.12 * reach
	rig.full_walk_speed = 0.6 * reach
	rig.bob_amp = 0.03 if float(lf[2]) > 1.6 else 0.012
	rig.melee_style = "bite"
	rig.ranged_style = "spit"
	rig.default_kind = str(spec.get("attack", "melee"))
	rig.mandible_open = 0.3
	rig.attack_anim = str(spec.get("attack_anim", ""))
	rig.finalize()
	return root


static func _template(sp: Dictionary) -> Dictionary:
	var br: Vector3 = sp.get("body", Vector3(0.14, 0.07, 0.22))
	var hr: Vector3 = sp.get("head", Vector3(0.06, 0.05, 0.06))
	var lf: Array = sp.get("legs", [1.0, 1.0, 1.0])
	var ll: float = sp.get("leg_len", 0.16)
	var hip_h: float = sp.get("stance", br.y + ll * 0.45)
	var segs: int = sp.get("segs", 6)
	var k := I.shape_key(sp, SHAPE_KEYS)
	var b := SkinB.new()
	var body := b.bone("Body", 0, Transform3D(Basis.IDENTITY, Vector3(0, hip_h, 0)))
	# Thorax: the front third, a little narrower, with a dark pronotum plate.
	b.add(body, I._cached("px_thx|%s" % br, func() -> Mesh: return Kit.ellipsoid(Vector3(br.x * 0.8, br.y * 0.82, br.z * 0.38),
			Callable(), 0.6, 12, 14)), "body", Transform3D(Basis.IDENTITY, Vector3(0, 0, -br.z * 0.5)))
	b.add(body, I._cached("px_pron|%s" % br, func() -> Mesh: return Kit.paint_plate(Kit.ellipsoid(Vector3(br.x * 0.84, br.y * 0.4,
			br.z * 0.3), Callable(), 0.7, 10, 12), func(p: Vector3) -> float: return smoothstep(0.0, br.y * 0.2, p.y))), "armor",
			Transform3D(Basis.IDENTITY, Vector3(0, br.y * 0.5, -br.z * 0.55)))
	# Abdomen: ringed oval, team paint along the back between the creases.
	var abd := b.bone("Abdomen", body, Transform3D(Basis.IDENTITY, Vector3(0, 0, -br.z * 0.15)))
	var ac := Vector3(0, 0, br.z * 0.55)
	b.add(abd, I._cached("px_abd|%s|%d" % [br, segs], func() -> Mesh:
		var spine := PackedVector3Array()
		var rx := PackedFloat32Array()
		var ry := PackedFloat32Array()
		var n := segs * 2 + 1
		for i in n:
			var t := float(i) / float(n - 1)
			var crease := 0.94 if i % 2 == 1 else 1.0
			var fat := sin(lerpf(0.08, 1.0, t) * PI * 0.92)
			spine.append(Vector3(0, br.y * 0.05 * sin(t * PI), lerpf(-br.z * 0.35, br.z * 0.95, t) + br.z * 0.15))
			rx.append(maxf(0.004, br.x * fat * crease))
			ry.append(maxf(0.004, br.y * fat * crease))
		return Kit.paint_plate(Kit.loft(spine, rx, ry, 16, 3), func(p: Vector3) -> float:
			return smoothstep(br.y * 0.4, br.y * 0.8, p.y) * (1.0 - smoothstep(0.25, 0.4, absf(p.x) / br.x)))), "body")
	if float(sp.get("blood", 0.0)) > 0.0:
		# Dorsal blood window: the last meal glowing through the plates.
		var bl: float = sp.blood
		b.add(abd, I._cached("px_blood|%s|%s" % [br, bl], func() -> Mesh: return Kit.ellipsoid(Vector3(br.x * 0.55, br.y * 0.35 * bl,
				br.z * 0.5), Callable(), 0.8, 10, 12)), "sac", Transform3D(Basis.IDENTITY, ac + Vector3(0, br.y * 0.72, 0)))
	Alien.role_sac(b, abd, ac, br * Vector3(1.0, 1.0, 0.6), str(sp.get("role_sac", "")))
	if int(sp.get("spikes", 0)) > 0:
		Alien.spine_row(b, abd, ac, br * Vector3(1.0, 1.0, 0.6), 1.0 + 0.25 * int(sp.spikes))
	var head := _head(b, body, sp, br, hr, k)
	var legs := _legs(b, body, sp, br, lf, ll, hip_h, k)
	var tmpl := b.commit()
	tmpl.rig = {"body": body, "head": head[0], "abdomen": abd, "mandibles": head[1], "antennae": head[2], "funiculi": [],
		"legs": legs}
	return tmpl


## Head capsule, eyes, beak (or the plague-doctor mask), stylet palps and
## antennae. Returns [head bone, mandible bones, antenna bones].
static func _head(b: SkinB, body: int, sp: Dictionary, br: Vector3, hr: Vector3, _k: String) -> Array:
	var head := b.bone("Head", body, Transform3D(Basis(Vector3.RIGHT, 0.25), Vector3(0, -br.y * 0.1, -br.z * 0.85)))
	b.add(head, I._cached("px_head|%s" % hr, func() -> Mesh: return Kit.ellipsoid(hr, Callable(), 0.55, 10, 12)), "head",
			Transform3D(Basis.IDENTITY, Vector3(0, 0, -hr.z * 0.6)))
	var beak: float = sp.get("beak", 0.08)
	var masked: bool = sp.get("mask", false)
	b.add(head, I._cached("px_beak|%s|%s|%s" % [hr, beak, masked], func() -> Mesh:
		var r0 := hr.x * (0.5 if masked else 0.18)
		return Kit.tube(PackedVector3Array([Vector3(0, -hr.y * 0.2, -hr.z * 1.3), Vector3(0, -hr.y * 0.6, -hr.z * 1.3 - beak * 0.6),
				Vector3(0, -hr.y * 1.1, -hr.z * 1.3 - beak)]), PackedFloat32Array([r0, r0 * 0.6, 0.003]), 8)),
			"mask" if masked else "dark")
	for sx in [-1.0, 1.0]:
		b.add(head, I._cached("px_eye|%s" % hr, func() -> Mesh: return Kit.ellipsoid(Vector3.ONE * hr.x * 0.22, Callable(), 1.0, 6, 8)),
				"eye", Transform3D(Basis.IDENTITY, Vector3(sx * hr.x * 0.7, hr.y * 0.35, -hr.z * 0.9)))
	if sp.get("crown", false):
		b.add(head, I._cached("px_crown|%s" % hr, func() -> Mesh:
			var roots := PackedVector3Array()
			var dirs := PackedVector3Array()
			for i in 5:
				var a := lerpf(-1.2, 1.2, i / 4.0)
				roots.append(Vector3(sin(a) * hr.x * 0.8, hr.y * 0.8, cos(a) * hr.z * 0.3 - hr.z * 0.5))
				dirs.append(Vector3(sin(a) * 0.3, 1.0, 0.2))
			return Kit.bristles(roots, dirs, hr.y * 1.4, hr.x * 0.12)), "trim")
	var mands: Array[int] = []
	var ants: Array[int] = []
	for sx in [-1.0, 1.0]:
		var m := b.bone("Mandible", head, Transform3D(Basis.IDENTITY, Vector3(sx * hr.x * 0.35, -hr.y * 0.4, -hr.z * 1.3)))
		b.add(m, I._cached("px_palp|%s|%s" % [hr, sx], func() -> Mesh: return Kit.tube(PackedVector3Array([Vector3.ZERO,
				Vector3(sx * hr.x * 0.15, -hr.y * 0.3, -hr.z * 0.3), Vector3(sx * hr.x * 0.05, -hr.y * 0.6, -hr.z * 0.45)]),
				PackedFloat32Array([hr.x * 0.1, hr.x * 0.07, 0.003]), 5)), "leg")
		mands.append(m)
		var a := b.bone("Antenna", head, Transform3D(Basis.IDENTITY, Vector3(sx * hr.x * 0.55, hr.y * 0.4, -hr.z * 1.1)))
		b.add(a, I._cached("px_ant|%s|%s" % [hr, sx], func() -> Mesh: return Kit.tube(PackedVector3Array([Vector3.ZERO,
				Vector3(sx * hr.x * 0.5, hr.y * 0.4, -hr.z * 0.5), Vector3(sx * hr.x * 0.9, hr.y * 0.2, -hr.z * 1.0)]),
				PackedFloat32Array([hr.x * 0.1, hr.x * 0.08, hr.x * 0.12]), 5)), "leg")
		ants.append(a)
	return [head, mands, ants]


## Six legs on the thorax. The hind pair takes `hind_thick` (flea springs),
## front tarsi get hooked claws when `claw` > 0 (lice grip hair with them).
static func _legs(b: SkinB, body: int, sp: Dictionary, br: Vector3, lf: Array, ll: float, hip_h: float, k: String) -> Array:
	var legs := []
	var yaws := [0.75, 0.05, -0.7]
	var claw: float = sp.get("claw", 0.0)
	for pair in 3:
		var f: float = lf[pair]
		var thick: float = float(sp.get("hind_thick", 1.0)) if pair == 2 else 1.0
		for side_i in 2:
			var sx := 1.0 if side_i == 0 else -1.0
			var yaw: float = yaws[pair] if sx > 0.0 else PI - yaws[pair]
			var leg := I._build_leg(b, body, {"hip": Vector3(sx * br.x * 0.6, -br.y * 0.45, -br.z * (0.65 - pair * 0.2)),
				"yaw": yaw, "coxa": Vector2(0.03, 0.01), "l1": ll * f * 0.95, "l2": ll * f, "l3": ll * f * 0.55,
				"r": 0.018 * thick * clampf(br.x / 0.12, 0.7, 1.6), "ta": 0.9, "reach": 0.62, "side": sx, "pair": pair,
				"offset": 0.0 if (pair + side_i) % 2 == 0 else 0.5, "spur": pair == 2, "spines": 2, "body_y": hip_h,
				"kind": "px%s|%s" % [k.hash(), pair]})
			if claw > 0.0 and pair < 2:
				b.add(leg.tarsus, I._cached("px_claw|%s|%s" % [claw, ll * f], func() -> Mesh: return Kit.tube(PackedVector3Array([
						Vector3(ll * f * 0.5, 0, 0), Vector3(ll * f * 0.5 + claw * 0.6, -claw * 0.3, 0),
						Vector3(ll * f * 0.5 + claw * 0.5, -claw, 0)]), PackedFloat32Array([0.012, 0.009, 0.002]), 5)), "dark")
			legs.append(leg)
	return legs
