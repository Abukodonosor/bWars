## Segmented body plan for the Centipede Swarm (docs/CENTIPEDES.md): one
## builder for centipedes, millipedes, velvet worms and severed segments,
## shaped per id by its SPEC. The trunk is a chain of segment bones
## (segment_rig.gd curls and waves it); every segment carries its tergite
## plate, a softer pleural underside and usually a jointed leg pair whose hip
## rides that segment. Legs step in a metachronal wave (each pair a little
## behind the one in front), the gait real centipedes use.
##
## Reading at RTS distance: a long low silhouette, a plated chain with a team
## band every few segments, many legs fanned out to the sides, a distinct
## head (venom claws, antennae, glowing ocelli: they hunt at night) and a
## tail (ultimate legs trailing back). Tier 2 adds raised armour plates,
## tier 3 gold-edged ones.
##
## SPEC keys (all optional except key):
##   plan       "centipede" | "millipede" | "velvet" | "chunk" (a severed piece)
##   segs, seg_len, width, height       trunk size (model units, before scale)
##   taper      Vector2(front, back) width falloff toward the ends
##   head       Vector3 head capsule radii;  claws: forcipule length factor
##   antenna    length;  beads: antenna segments;  horns: crown horn count
##   leg_len, leg_r, leg_every (a leg pair on every k-th segment), fringe
##              (static extra legs per segment: millipedes), ultimate (tail
##              legs length), rear (radians the front of the body rears up)
##   spikes     lateral spike length;  dorsal: dorsal spike length
##   tier, glow (bioluminescent side spots, Color), band_every, tail_segs
##   colors     {body, head, tail, leg, plate, band}
##   undulate, wave_len, stride, scale, attack_anim, ranged
extends RefCounted

const Kit := preload("res://scripts/models/mesh_kit.gd")
const Mat := preload("res://scripts/models/chitin_materials.gd")
const SegRig := preload("res://scripts/models/segment_rig.gd")
const SkinB := preload("res://scripts/models/skin_builder.gd")
const I := preload("res://scripts/models/insect_builder.gd")

## Faction glows (docs/CENTIPEDES.md).
const BIO := Color("5cffb0")
const VENOM := Color("ff7a2f")
const SPORE := Color("e8d26a")
const GOLD := Color(0.85, 0.63, 0.22)

## Scolopendra default: glossy black-green trunk, orange-red head and tail,
## yellow legs.
const PALETTE := {"body": Color(0.05, 0.08, 0.06), "head": Color(0.62, 0.16, 0.05), "tail": Color(0.6, 0.18, 0.05),
	"leg": Color(0.78, 0.6, 0.12), "plate": Color(0.09, 0.1, 0.09), "under": Color(0.12, 0.1, 0.07)}


## `deco(b, bones, spec)` adds the id's own parts before the mesh is frozen
## (roles: sac, glow, venom, spore, fungus, egg, slime, rock, trim, armor).
static func build(spec: Dictionary, team: Color, deco := Callable()) -> Node3D:
	var key := "cent|%s" % spec.get("key", "")
	var tmpl: Dictionary = I._templates.get(key, {})
	if tmpl.is_empty():
		tmpl = _template(spec, deco)
		I._templates[key] = tmpl
	var root := _instance(spec, tmpl, materials(spec, team))
	var rig := root as SegRig
	var plan: String = spec.get("plan", "centipede")
	rig.stride = float(spec.get("stride", 0.32))
	rig.step_height = float(spec.get("step", 0.05))
	rig.full_walk_speed = 0.5
	rig.bob_amp = 0.006
	rig.melee_style = "bite"
	rig.ranged_style = "spray"
	rig.default_kind = "ranged" if spec.get("ranged", false) else "melee"
	rig.mandible_open = 0.9 if plan == "centipede" else 0.4
	rig.attack_anim = str(spec.get("attack_anim", ""))
	rig.undulate = float(spec.get("undulate", 0.05 if plan != "millipede" else 0.02))
	rig.wave_len = float(spec.get("wave_len", 6.0))
	rig.turn_bend = float(spec.get("turn_bend", 0.12))
	rig.finalize()
	return root


static func materials(spec: Dictionary, team: Color) -> Dictionary:
	var pal := PALETTE.duplicate()
	pal.merge(spec.get("colors", {}), true)
	var plan: String = spec.get("plan", "centipede")
	var soft := plan == "velvet"
	var glow: Color = spec.get("glow", BIO)
	var shell := {"clearcoat": 1.0, "clearcoat_roughness": 0.05, "roughness": 0.26, "pitting": 0.2, "pit_scale": 50.0,
		"specular": 0.65, "rim": 0.3}
	if soft:
		shell = {"clearcoat": 0.0, "roughness": 0.85, "fuzz": 0.7, "fuzz_color": pal.body.lightened(0.35), "pitting": 0.0,
			"mottling": 0.35, "mottle_scale": 40.0, "rim": 0.45, "rim_tint": 0.7}
	return {
		"body": I._chitin(pal.body, team, shell),
		"head": I._chitin(pal.head, team, shell.merged({"pitting": 0.35}, true)),
		"tail": I._chitin(pal.tail, team, shell),
		"under": I._chitin(pal.under, team, {"roughness": 0.5, "clearcoat": 0.3, "pitting": 0.1, "team_plate_mix": 0.0}),
		"leg": I._chitin(pal.leg, team, {"translucency": 0.35, "pitting": 0.1, "rim": 0.3, "clearcoat": 0.8,
			"band_freq": float(spec.get("leg_bands", 0.0)), "band_axis": Vector3(1, 0, 0), "band_strength": 0.7,
			"band_color": pal.leg.darkened(0.7)}),
		"armor": I._chitin(pal.plate, team, {"team_plate_mix": 0.85, "clearcoat": 1.0, "clearcoat_roughness": 0.04,
			"roughness": 0.2, "striae": 0.3, "striae_freq": 60.0, "specular": 0.8, "rim": 0.35}),
		"trim": I._chitin(GOLD, team, {"roughness": 0.2, "clearcoat": 1.0, "specular": 0.9, "team_plate_mix": 0.0}),
		"dark": I._chitin(Color(0.03, 0.02, 0.02), team, {"roughness": 0.15, "clearcoat": 1.0, "specular": 0.9}),
		"eye": I._eye(team, 0.9),
		"glow": Mat.glow(glow, 1.6, {"skinned": true}),
		"venom": Mat.glow(VENOM, 2.2, {"skinned": true, "translucency": 0.8}),
		"spore": Mat.glow(SPORE, 1.2, {"skinned": true, "base_color": SPORE.darkened(0.4), "roughness": 0.8,
			"clearcoat": 0.0, "mottling": 0.4, "mottle_scale": 30.0}),
		"sac": Mat.glow(spec.get("sac", Color(0.75, 0.95, 0.2)), 0.9, {"skinned": true, "base_color": Color(0.35, 0.45, 0.1),
			"translucency": 0.9, "roughness": 0.12, "clearcoat": 1.0, "fresnel_glow": 1.4, "mottling": 0.25, "mottle_scale": 8.0}),
		"egg": Mat.glow(BIO, 0.9, {"skinned": true, "base_color": Color(0.82, 0.9, 0.85), "translucency": 0.9,
			"roughness": 0.1, "clearcoat": 1.0, "fresnel_glow": 1.2}),
		"fungus": Mat.matte(Color(0.86, 0.82, 0.7), {"skinned": true, "translucency": 0.5, "mottling": 0.4,
			"mottle_scale": 25.0, "emission_color": BIO, "fresnel_glow": 0.25}),
		"slime": Mat.chitin(Color(0.9, 0.92, 0.88), team, 0.0, {"skinned": true, "roughness": 0.05, "clearcoat": 1.0,
			"translucency": 0.7, "specular": 1.0, "pitting": 0.0}),
		"rock": Mat.matte(Color(0.42, 0.38, 0.33), {"skinned": true, "pitting": 0.5, "pit_scale": 20.0, "mottling": 0.4}),
	}


static func _instance(spec: Dictionary, tmpl: Dictionary, mats: Dictionary) -> Node3D:
	var rig := SegRig.new()
	rig.name = String(spec.get("key", "Centipede")).to_pascal_case()
	rig.scale = Vector3.ONE * float(spec.get("scale", 1.0))
	rig.mesh = SkinB.instance(tmpl, rig, mats)
	rig.skeleton = rig.mesh.get_parent() as Skeleton3D
	rig.set_meta("template", tmpl)
	I.apply_rig(rig, tmpl.rig)
	for s: int in tmpl.rig.segments:
		rig.segments.append(s)
	for k: int in tmpl.rig.leg_segment:
		rig.leg_segment.append(k)
	return rig


# --- template ---

static func _template(sp: Dictionary, deco: Callable) -> Dictionary:
	var plan: String = sp.get("plan", "centipede")
	var n: int = sp.get("segs", 10)
	var L: float = sp.get("seg_len", 0.16)
	var W: float = sp.get("width", 0.13)
	var H: float = sp.get("height", 0.07)
	var taper: Vector2 = sp.get("taper", Vector2(0.15, 0.35))
	var tier: int = sp.get("tier", 1)
	var leg_len: float = sp.get("leg_len", 0.16)
	var leg_r: float = sp.get("leg_r", 0.018)
	var leg_every: int = sp.get("leg_every", 1)
	var hip_h: float = sp.get("hip_h", H * 0.9 + leg_len * 0.22)
	var band_every: int = sp.get("band_every", 3)
	var tail_segs: int = sp.get("tail_segs", 2)
	var rear: float = sp.get("rear", 0.0)
	var b := SkinB.new()
	var body_z := -float(n - 1) * L * 0.5 + L * 0.4
	# A reared front pivots about the joint behind it: lift Body so that joint
	# (and the level trunk behind) stays at hip height.
	var body := b.bone("Body", 0, Transform3D(Basis(Vector3.RIGHT, rear), Vector3(0, hip_h + L * sin(rear), body_z)))
	var bones := [body]
	var ws := PackedFloat32Array()
	var hs := PackedFloat32Array()
	for i in n:
		var t := float(i) / maxf(n - 1, 1)
		var f := 1.0 - taper.x * pow(1.0 - t, 3.0) - taper.y * pow(t, 2.5)
		ws.append(W * f)
		hs.append(H * lerpf(1.0, 0.85, t) * (0.9 + 0.1 * f))
	for i in range(1, n):
		# The first joint behind a reared front drops the trunk back to level.
		var pitch := -rear if i == 1 else 0.0
		bones.append(b.bone("Segment", bones[i - 1], Transform3D(Basis(Vector3.RIGHT, pitch), Vector3(0, 0, L))))
	# Trunk plates.
	for i in n:
		_add_segment(b, bones[i], sp, plan, i, n, ws[i], hs[i], L, tier, band_every, tail_segs, hip_h)
	# Legs: hips ride their segment; Body-space rest positions for the IK.
	var legs := []
	var leg_seg := []
	var pair := 0
	var phase_step: float = sp.get("wave", 0.14)
	var first_leg: int = 1 if rear > 0.2 else 0
	for i in range(first_leg, n):
		if i % leg_every != 0 and i != n - 1:
			continue
		if plan == "chunk" and i == 0:
			continue
		var t := float(i) / maxf(n - 1, 1)
		var yaw := lerpf(0.6, -0.8, t)
		var l := leg_len * lerpf(0.85, 1.12, t)
		var seg_rest := b.global_rest(bones[i])
		var body_rest := b.global_rest(body)
		for side_i in 2:
			var sx := 1.0 if side_i == 0 else -1.0
			var hip_model := seg_rest * Vector3(sx * ws[i] * 0.72, -hs[i] * 0.3, 0.0)
			var hip_body := body_rest.affine_inverse() * hip_model
			var s := {"hip": hip_body, "yaw": yaw if sx > 0.0 else PI - yaw, "coxa": Vector2(leg_r * 2.0, -leg_r * 0.5),
				"l1": l * 0.42, "l2": l * 0.46, "l3": l * 0.3, "r": leg_r * (1.25 if plan == "velvet" else 1.0),
				"ta": 0.7, "reach": 0.78, "side": sx, "pair": pair,
				"offset": fposmod(pair * phase_step + (0.5 if sx < 0.0 else 0.0), 1.0),
				"spur": false, "spines": 1 if plan == "centipede" else 0, "body_y": hip_h,
				"kind": "%s_%s" % [sp.get("key", ""), snappedf(l, 0.001)]}
			var leg := _leg(b, body, s)
			# Rest foot from the real hip position (Body sits off the origin).
			var dir := Vector3(cos(s.yaw), 0, -sin(s.yaw))
			var reach: float = s.coxa.x + (s.l1 + s.l2 + s.l3) * s.reach
			leg.rest_foot = Vector3(hip_model.x, 0, hip_model.z) + dir * reach
			legs.append(leg)
			leg_seg.append(i)
		pair += 1
	# Static fringe legs (millipedes: "hundreds of legs").
	var fringe: int = sp.get("fringe", 0)
	if fringe > 0:
		for i in n:
			b.add(bones[i], _fringe(ws[i], hs[i], L, hip_h, fringe, leg_r * 0.8), "leg")
	# Tail: ultimate legs trailing back (scolopendra), or a blunt end.
	var ult: float = sp.get("ultimate", 0.0)
	if ult > 0.0:
		b.add(bones[n - 1], _ultimate_legs(ws[n - 1], hs[n - 1], L, ult, leg_r), "tail")
	# Head.
	var head_r: Vector3 = sp.get("head", Vector3(W * 1.05, H * 0.85, L * 0.75))
	var head := b.bone("Head", body, Transform3D(Basis(Vector3.RIGHT, -rear * 0.6), Vector3(0, 0.0, -L * 0.5)))
	var rig := {"body": body, "head": head, "abdomen": -1, "mandibles": [], "antennae": [], "funiculi": [], "legs": legs}
	_add_head(b, head, sp, plan, head_r, rig)
	var segs_only := []
	for i in range(1, n):
		segs_only.append(bones[i])
	if deco.is_valid():
		deco.call(b, {"body": body, "head": head, "segs": bones, "w": ws, "h": hs, "L": L, "hip_h": hip_h,
			"head_r": head_r}, sp)
	var tmpl := b.commit()
	rig["segments"] = segs_only
	rig["leg_segment"] = leg_seg
	tmpl.rig = rig
	return tmpl


static func _add_segment(b: SkinB, bone: int, sp: Dictionary, plan: String, i: int, n: int, w: float, h: float, L: float,
		tier: int, band_every: int, tail_segs: int, hip_h: float) -> void:
	var tail := i >= n - tail_segs
	var role := "tail" if tail else "body"
	var band := band_every > 0 and i % band_every == band_every - 1 and i < n - 1
	match plan:
		"millipede":
			# Round ring plate with a raised rim: a stack of barrels.
			var ring := Kit.ellipsoid(Vector3(w, h, L * 0.6), func(t: float) -> float: return 0.88 + 0.12 * sin(t * PI), 0.5, 10, 16)
			b.add(bone, Kit.paint_plate(ring, func(p: Vector3) -> float:
				return smoothstep(L * 0.3, L * 0.5, absf(p.z)) * smoothstep(-h * 0.2, h * 0.3, p.y)), role)
			b.add(bone, _rim(w * 1.02, h * 1.02, L * 0.08), "armor" if tier >= 2 else "under", Transform3D(Basis.IDENTITY, Vector3(0, 0, L * 0.42)))
		"velvet":
			# Soft annulus with fine creases; orange dots along the sides.
			b.add(bone, Kit.ellipsoid(Vector3(w, h, L * 0.62), func(t: float) -> float: return 0.85 + 0.15 * sin(t * PI), 0.6, 8, 14), role)
			for sx in [-1.0, 1.0]:
				b.add(bone, Kit.ellipsoid(Vector3.ONE * w * 0.14, Callable(), 1.0, 5, 6), "venom",
						Transform3D(Basis.IDENTITY, Vector3(sx * w * 0.7, h * 0.55, 0.0)))
		_:
			# Flat tergite plate over a softer pleural underside.
			var plate := Kit.ellipsoid(Vector3(w, h * 0.6, L * 0.72), func(t: float) -> float: return pow(sin(t * PI), 0.3), 0.5, 8, 16)
			if band:
				plate = Kit.paint_plate(plate, func(p: Vector3) -> float: return smoothstep(0.0, h * 0.3, p.y))
			b.add(bone, plate, role, Transform3D(Basis.IDENTITY, Vector3(0, h * 0.2, 0)))
			b.add(bone, Kit.ellipsoid(Vector3(w * 0.85, h * 0.5, L * 0.55), Callable(), 0.6, 6, 12), "under",
					Transform3D(Basis.IDENTITY, Vector3(0, -h * 0.15, 0)))
			# Median keel: a ridge down the back, so the plates read as armour.
			b.add(bone, Kit.ellipsoid(Vector3(w * 0.12, h * 0.25, L * 0.6), Callable(), 0.7, 5, 8), role,
					Transform3D(Basis.IDENTITY, Vector3(0, h * 0.68, 0)))
	# Tier 2+: raised armour plate with a team stripe; tier 3 gold rim.
	if tier >= 2 and plan != "millipede":
		var pl := Kit.ellipsoid(Vector3(w * 0.78, h * 0.25, L * 0.45), Callable(), 0.6, 6, 12)
		pl = Kit.paint_plate(pl, func(p: Vector3) -> float: return 1.0 - smoothstep(w * 0.2, w * 0.35, absf(p.x)))
		b.add(bone, pl, "armor", Transform3D(Basis(Vector3.RIGHT, -0.08), Vector3(0, h * 0.62, -L * 0.05)))
	if tier >= 3 and i % 2 == 0:
		b.add(bone, _rim(w * 0.92, h * 0.7, L * 0.04), "trim", Transform3D(Basis.IDENTITY, Vector3(0, h * 0.25, L * 0.45)))
	# Spikes: lateral paranota, and dorsal spines on the big ones.
	var spike: float = sp.get("spikes", 0.0)
	if spike > 0.0 and plan != "velvet":
		for sx in [-1.0, 1.0]:
			b.add(bone, Kit.tube(PackedVector3Array([Vector3(sx * w * 0.8, h * 0.2, -L * 0.1), Vector3(sx * (w + spike * 0.5), h * 0.25, L * 0.12),
					Vector3(sx * (w + spike), h * 0.3, L * 0.4)]), PackedFloat32Array([h * 0.22, h * 0.12, 0.003]), 6),
					"armor" if tier >= 2 else role)
	var dorsal: float = sp.get("dorsal", 0.0)
	if dorsal > 0.0 and i % 2 == 1:
		b.add(bone, Kit.tube(PackedVector3Array([Vector3(0, h * 0.6, 0), Vector3(0, h * 0.6 + dorsal * 0.6, L * 0.1),
				Vector3(0, h * 0.6 + dorsal, L * 0.35)]), PackedFloat32Array([w * 0.16, w * 0.08, 0.004]), 6), "dark")
	# Bioluminescent side spots (nocturnal hunters).
	if sp.has("glow") and i % 2 == 0:
		for sx in [-1.0, 1.0]:
			b.add(bone, Kit.ellipsoid(Vector3(w * 0.13, h * 0.16, L * 0.16), Callable(), 1.0, 5, 6), "glow",
					Transform3D(Basis.IDENTITY, Vector3(sx * w * 0.86, 0.0, 0.0)))


## Light leg chain (hip -> femur -> tibia -> tarsus, the bones the rig's IK
## expects, as insect_builder._build_leg) with low-poly segments: a
## centipede has 10-20 pairs, so each leg must cost a fraction of an ant's.
static func _leg(b: SkinB, body: int, s: Dictionary) -> Dictionary:
	var hip := b.bone("Leg", body, Transform3D(Basis(Vector3.UP, s.yaw), s.hip))
	var coxa: Vector2 = s.coxa
	var femur := b.bone("Femur", hip, Transform3D(Basis.IDENTITY, Vector3(coxa.x, coxa.y, 0)))
	var tibia := b.bone("Tibia", femur, Transform3D(Basis.IDENTITY, Vector3(s.l1, 0, 0)))
	var tarsus := b.bone("Tarsus", tibia, Transform3D(Basis.IDENTITY, Vector3(s.l2, 0, 0)))
	var r: float = s.r
	var k: String = "cleg|%s|%s|%s|%s|%s" % [s.l1, s.l2, s.l3, r, s.spines]
	b.add(hip, I._cached(k + "|coxa", func() -> Mesh: return Kit.limb(coxa.length() + r, r * 1.5, r * 1.15, 1.0, 5, 0.7)),
			"leg", Transform3D(Basis(Vector3.BACK, coxa.angle()), Vector3.ZERO))
	b.add(femur, I._cached(k + "|femur", func() -> Mesh:
		var parts := [[Kit.limb(s.l1, r * 1.05, r * 0.85, 1.25, 6)]]
		if s.spines > 0:
			parts.append([Kit.bristles(PackedVector3Array([Vector3(s.l1 * 0.5, r * 0.8, 0), Vector3(s.l1 * 0.8, r * 0.7, 0)]),
					PackedVector3Array([Vector3(1, 1, 0), Vector3(1, 1, 0)]), r * 2.0, r * 0.3)])
		return Kit.merge(parts)), "leg")
	b.add(tibia, I._cached(k + "|tibia", func() -> Mesh: return Kit.limb(s.l2, r * 0.85, r * 0.7, 1.05, 6)), "leg")
	b.add(tarsus, I._cached(k + "|tarsus", func() -> Mesh: return Kit.tube(PackedVector3Array([Vector3.ZERO,
			Vector3(s.l3 * 0.6, 0, 0), Vector3(s.l3, -r * 0.4, 0)]), PackedFloat32Array([r * 0.7, r * 0.5, r * 0.08]), 5)), "leg")
	return {"hip": hip, "femur": femur, "tibia": tibia, "tarsus": tarsus, "hip_pos": s.hip,
		"coxa": coxa, "l1": s.l1, "l2": s.l2, "l3": s.l3, "ta": s.ta, "rest_foot": Vector3.ZERO, "yaw": s.yaw,
		"side": s.side, "pair": s.pair, "offset": s.offset}


## Thin closed ring around the body (ring plate rims, gold trim).
static func _rim(rx: float, ry: float, r: float) -> ArrayMesh:
	var pts := PackedVector3Array()
	var rs := PackedFloat32Array()
	for k in 17:
		var a := float(k) / 16.0 * PI
		pts.append(Vector3(cos(a) * rx, sin(a) * ry, 0))
		rs.append(r)
	return Kit.tube(pts, rs, 6, 0.8)


## Millipede fringe: `count` short legs per side reaching the ground.
static func _fringe(w: float, h: float, L: float, hip_h: float, count: int, r: float) -> ArrayMesh:
	var parts := []
	for sx in [-1.0, 1.0]:
		for k in count:
			var z := lerpf(-L * 0.3, L * 0.3, (k + 0.5) / count)
			var a := Vector3(sx * w * 0.6, -h * 0.5, z)
			var foot := Vector3(sx * (w + hip_h * 0.45), -hip_h + 0.02, z + L * 0.1)
			var knee := Vector3(sx * (w + hip_h * 0.25), -h * 0.4, z)
			parts.append([Kit.tube(PackedVector3Array([a, knee, foot]), PackedFloat32Array([r, r * 0.8, r * 0.4]), 5)])
	return Kit.merge(parts)


static func _ultimate_legs(w: float, h: float, L: float, length: float, r: float) -> ArrayMesh:
	var parts := []
	for sx in [-1.0, 1.0]:
		var path := Kit.smooth_path(PackedVector3Array([Vector3(sx * w * 0.5, 0, L * 0.2), Vector3(sx * w * 1.1, -h * 0.1, L * 0.2 + length * 0.4),
				Vector3(sx * w * 1.5, -h * 0.25, L * 0.2 + length * 0.8), Vector3(sx * w * 1.6, -h * 0.4, L * 0.2 + length)]),
				PackedFloat32Array([r * 1.6, r * 1.3, r * 1.0, r * 0.4]), 3)
		parts.append([Kit.tube(path[0], path[1], 7)])
		var roots := PackedVector3Array()
		var dirs := PackedVector3Array()
		for k in 4:
			roots.append(path[0][int(path[0].size() * (0.2 + k * 0.18))])
			dirs.append(Vector3(sx * 0.6, 0.4, 0.6))
		parts.append([Kit.bristles(roots, dirs, r * 3.0, r * 0.5)])
	return Kit.merge(parts)


static func _add_head(b: SkinB, head: int, sp: Dictionary, plan: String, hr: Vector3, rig: Dictionary) -> void:
	var head_role := "head"
	match plan:
		"millipede":
			b.add(head, Kit.ellipsoid(hr, func(t: float) -> float: return 0.75 + 0.25 * sin(t * PI), 0.55, 10, 14), head_role,
					Transform3D(Basis.IDENTITY, Vector3(0, -hr.y * 0.1, -hr.z * 0.8)))
		"chunk":
			# Torn front: a glowing wound where the head was.
			b.add(head, Kit.ellipsoid(Vector3(hr.x, hr.y, hr.z * 0.4), Callable(), 0.8, 8, 12), "glow",
					Transform3D(Basis.IDENTITY, Vector3(0, 0, -hr.z * 0.3)))
			return
		_:
			var cap := Kit.ellipsoid(hr, func(t: float) -> float: return 0.7 + 0.3 * sin(t * PI * 0.8 + 0.3), 0.55, 10, 16)
			b.add(head, cap, head_role, Transform3D(Basis.IDENTITY, Vector3(0, hr.y * 0.15, -hr.z * 0.85)))
	# Ocelli clusters: glowing, so the head reads at night.
	var eye_r := hr.x * (0.12 if plan != "velvet" else 0.08)
	for sx in [-1.0, 1.0]:
		for k in (4 if plan == "centipede" else 1):
			b.add(head, Kit.ellipsoid(Vector3.ONE * eye_r * (1.0 - k * 0.12), Callable(), 1.0, 6, 8), "eye",
					Transform3D(Basis.IDENTITY, Vector3(sx * hr.x * (0.62 + 0.08 * (k % 2)), hr.y * (0.45 + 0.15 * (k / 2)),
					-hr.z * (1.25 - 0.18 * (k / 2)) - 0.0)))
	# Antennae (rig sweeps them).
	var al: float = sp.get("antenna", hr.z * 4.0)
	var beads: int = sp.get("beads", 14 if plan == "centipede" else 7)
	for sx in [-1.0, 1.0]:
		var a := b.bone("Antenna", head, Transform3D(Basis.IDENTITY, Vector3(sx * hr.x * 0.35, hr.y * 0.3, -hr.z * 1.6)))
		b.add(a, _antenna(sx, al, beads, hr.x * (0.12 if plan != "velvet" else 0.2), plan == "millipede"), "leg" if plan != "velvet" else "body")
		rig.antennae.append(a)
	# Jaws: venom claws (forcipules), small mandibles, or slime papillae.
	var claws: float = sp.get("claws", 1.0 if plan == "centipede" else 0.0)
	for sx in [-1.0, 1.0]:
		var m := b.bone("Mandible", head, Transform3D(Basis.IDENTITY, Vector3(sx * hr.x * 0.55, -hr.y * 0.45, -hr.z * 1.2)))
		if claws > 0.0:
			b.add(m, _claw(sx, hr.z * 1.6 * claws, hr.x * 0.3 * sqrt(claws)), "head")
			b.add(m, Kit.ellipsoid(Vector3.ONE * hr.x * 0.09 * sqrt(claws), Callable(), 1.0, 6, 8), "venom",
					Transform3D(Basis.IDENTITY, _claw_tip(sx, hr.z * 1.6 * claws) + Vector3(0, -hr.x * 0.06, 0)))
		elif plan == "velvet":
			b.add(m, Kit.tube(PackedVector3Array([Vector3.ZERO, Vector3(sx * hr.x * 0.15, -hr.y * 0.1, -hr.z * 0.5)]),
					PackedFloat32Array([hr.x * 0.22, hr.x * 0.08]), 7), "slime")
		else:
			b.add(m, Kit.tube(PackedVector3Array([Vector3.ZERO, Vector3(sx * hr.x * 0.05, -hr.y * 0.1, -hr.z * 0.3),
					Vector3(-sx * hr.x * 0.15, -hr.y * 0.15, -hr.z * 0.45)]), PackedFloat32Array([hr.x * 0.12, hr.x * 0.09, 0.004]), 6), "dark")
		rig.mandibles.append(m)
	# Crown of horns (Leviathan, Warlord).
	var horns: int = sp.get("horns", 0)
	for k in horns:
		var a := lerpf(-1.2, 1.2, float(k) / maxf(horns - 1, 1))
		var base := Vector3(sin(a) * hr.x * 0.8, hr.y * 0.6, -hr.z * 0.5 + cos(a) * hr.z * 0.3)
		var hl: float = sp.get("horn_len", hr.y * 2.5) * (1.0 - 0.35 * absf(a) / 1.2)
		b.add(head, Kit.tube(PackedVector3Array([base, base + Vector3(sin(a) * hl * 0.25, hl * 0.6, hl * 0.25),
				base + Vector3(sin(a) * hl * 0.45, hl, hl * 0.7)]), PackedFloat32Array([hr.x * 0.14, hr.x * 0.08, 0.004]), 7),
				"trim" if int(sp.get("tier", 1)) >= 3 else "dark")


## Beaded antenna sweeping forward and out, `beads` segments.
static func _antenna(sx: float, length: float, beads: int, r: float, club: bool) -> ArrayMesh:
	var parts := []
	var p := Vector3.ZERO
	var dir := Vector3(sx * 0.35, 0.3, -1.0).normalized()
	var seg := length / beads
	for k in beads:
		dir = (dir + Vector3(sx * 0.03, -0.035, 0)).normalized()
		var q := p + dir * seg
		var rr := r * lerpf(1.0, 0.5, float(k) / beads)
		if club and k >= beads - 2:
			rr = r * 1.3
		parts.append([Kit.ellipsoid(Vector3(rr, rr, seg * 0.62), Callable(), 0.8, 5, 6),
			Transform3D(Basis.looking_at(-(q - p).normalized()), p.lerp(q, 0.5))])
		p = q
	return Kit.merge(parts)


## Forcipule: a thick base sweeping forward, curving in to a black hook.
static func _claw(sx: float, length: float, r: float) -> ArrayMesh:
	var path := Kit.smooth_path(PackedVector3Array([Vector3.ZERO, Vector3(sx * length * 0.12, 0, -length * 0.45),
			Vector3(sx * length * 0.02, 0.0, -length * 0.85), _claw_tip(sx, length)]),
			PackedFloat32Array([r, r * 0.85, r * 0.5, r * 0.06]), 3)
	var parts := [[Kit.tube(path[0], path[1], 8)]]
	# Inner teeth on the base (tooth-plates).
	parts.append([Kit.bristles(PackedVector3Array([Vector3(-sx * r * 0.5, 0, -length * 0.2), Vector3(-sx * r * 0.4, 0, -length * 0.35)]),
			PackedVector3Array([Vector3(-sx, 0, -0.6), Vector3(-sx, 0, -0.5)]), r * 1.1, r * 0.35)])
	return Kit.merge(parts)


static func _claw_tip(sx: float, length: float) -> Vector3:
	return Vector3(-sx * length * 0.32, -length * 0.08, -length * 1.0)
