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
extends "res://scripts/models/centipede_anatomy/centipede_parts.gd"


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
