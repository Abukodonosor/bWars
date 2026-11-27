## The alien-warrior overlay shared by the ant and spider anatomies (user's
## reference image, docs/ART_DIRECTION.md): an armoured helmet over the head
## with brow spikes, a wide toothed maw, a flared spiked hood on the neck,
## a row of segment spikes along the abdomen, and the role parts (sacs,
## tank head plates and horns). Parts are skinned to the anatomy's bones
## through SkinBuilder.add(), so they move with the rig and bake into
## statues. Materials: "armor", "dark" (from the anatomy) plus "tooth" and
## "role_sac" from mats() below.
extends RefCounted

const Kit := preload("res://scripts/models/mesh_kit.gd")
const Mat := preload("res://scripts/models/chitin_materials.gd")
const I := preload("res://scripts/models/insect_builder.gd")

const SAC_COLORS := {"acid": Color("7dff6a"), "heal": Color("9fffe0"), "fire": Color("ff5a1f"),
	"oil": Color(0.16, 0.1, 0.22), "mud": Color(0.3, 0.2, 0.1)}


## Extra materials the overlay needs, merged into the anatomy's mats.
static func mats(team: Color, role: String) -> Dictionary:
	var out := {"tooth": I._chitin(Color(0.78, 0.7, 0.52), team, {"roughness": 0.25, "clearcoat": 1.0, "specular": 0.8,
		"pitting": 0.0, "team_plate_mix": 0.0, "rim": 0.5, "rim_tint": 0.8})}
	var c: Color = SAC_COLORS.get(role, Color.WHITE)
	match role:
		"acid", "fire", "heal":
			var energy := 1.6 if role == "fire" else (0.5 if role == "heal" else 0.9)
			out.role_sac = Mat.glow(c, energy, {"base_color": c.darkened(0.45), "translucency": 0.9, "fresnel_glow": 1.4,
				"clearcoat": 1.0, "roughness": 0.15, "skinned": true, "band_freq": 11.0, "band_axis": Vector3(1, 0.3, 0),
				"band_strength": 0.3, "band_color": c.darkened(0.6)})
		"oil", "mud":
			out.role_sac = I._chitin(c, team, {"roughness": 0.08 if role == "oil" else 0.75, "clearcoat": 1.0 if role == "oil" else 0.0,
				"specular": 0.9 if role == "oil" else 0.2, "pitting": 0.0 if role == "oil" else 0.5, "team_plate_mix": 0.0,
				"mottling": 0.1 if role == "oil" else 0.45})
	return out


## Ant overlay. `hc`/`hr`: head centre and radii in head-bone space; `gr`:
## gaster radii (the gaster sits at z = gr.z * 0.95 in abdomen space).
static func ant(b: Object, sp: Dictionary, body: int, head: int, abd: int, hc: Vector3, hr: Vector3, gr: Vector3,
		tl: float) -> void:
	var tank: bool = sp.get("tank", false)
	var g := grow(sp)
	helmet(b, head, hc + Vector3(0, hr.y * 0.45, hr.z * 0.05), hr * (Vector3(1.35, 0.7, 1.15) if tank else Vector3(1.12, 0.55, 1.0)),
			tank or g >= 1.5)
	maw(b, head, hc + Vector3(0, -hr.y * 0.5, -hr.z * 0.8), hr.x * 0.55, hr.y * 0.38 * g)
	hood(b, body, Vector3(0, 0.08, -0.2 * tl), 0.13 * float(sp.get("thorax", 1.0)) * g)
	spine_row(b, abd, Vector3(0, 0.02, gr.z * 0.95), gr, g)
	role_sac(b, abd, Vector3(0, 0.02, gr.z * 0.95), gr, str(sp.get("role_sac", "")))


## Spider overlay. `ps`: prosoma scale; `ar`/`ac`: abdomen radii and centre.
static func spider(b: Object, sp: Dictionary, body: int, head: int, abd: int, ps: Vector3, ar: Vector3, ac: Vector3) -> void:
	var tank: bool = sp.get("tank", false)
	var g := grow(sp)
	var hr := Vector3(0.085, 0.05, 0.075) * ps
	helmet(b, head, Vector3(0, 0.05 * ps.y, 0.0), hr * (Vector3(1.4, 1.1, 1.3) if tank else Vector3.ONE), tank or g >= 1.5)
	maw(b, head, Vector3(0, -0.025 * ps.y, -0.06 * ps.z), hr.x * 0.6, hr.y * 0.6 * g)
	hood(b, body, Vector3(0, 0.07 * ps.y, -0.06 * ps.z), 0.1 * ps.x * g)
	spine_row(b, abd, ac, ar, g)
	role_sac(b, abd, ac, ar, str(sp.get("role_sac", "")))


## Evolution growth of the alien parts: T1 1.0, T2 1.25 (bigger hood,
## longer teeth and spines), T3 1.5 (also the horned helmet).
static func grow(sp: Dictionary) -> float:
	return [1.0, 1.0, 1.25, 1.5][clampi(int(sp.get("tier", 1)), 1, 3)]


## Armoured head shell with a brow ridge of forward spikes; tanks get a
## bigger plate and two forward horns.
static func helmet(b: Object, bone: int, at: Vector3, r: Vector3, tank: bool) -> void:
	b.add(bone, I._cached("al_helm|%s|%s" % [r, tank], func() -> Mesh:
		var parts := [[Kit.ellipsoid(r, func(t: float) -> float: return 0.9 + 0.1 * sin(t * PI * 5.0), 0.6, 12, 16), Transform3D.IDENTITY]]
		var roots := PackedVector3Array()
		var dirs := PackedVector3Array()
		for i in 5:
			var a := lerpf(-1.0, 1.0, i / 4.0)
			roots.append(Vector3(sin(a) * r.x * 0.85, r.y * 0.5, -cos(a) * r.z * 0.7))
			dirs.append(Vector3(sin(a) * 0.6, 0.7, -0.8))
		parts.append([Kit.bristles(roots, dirs, r.y * (1.1 if tank else 0.8), r.x * 0.12)])
		if tank:
			for sx in [-1.0, 1.0]:
				var base := Vector3(sx * r.x * 0.5, r.y * 0.3, -r.z * 0.75)
				var path := Kit.smooth_path(PackedVector3Array([base, base + Vector3(sx * r.x * 0.3, r.y * 0.6, -r.z * 0.5),
						base + Vector3(sx * r.x * 0.2, r.y * 1.6, -r.z * 0.9)]), PackedFloat32Array([r.x * 0.2, r.x * 0.12, 0.003]), 4)
				parts.append([Kit.tube(path[0], path[1], 7, 0.7, false, true)])
		return Kit.merge(parts)), "armor", Transform3D(Basis.IDENTITY, at))


## Wide toothed maw: a row of fangs along the mouth edge, pointing down.
static func maw(b: Object, bone: int, at: Vector3, half_w: float, tooth: float) -> void:
	b.add(bone, I._cached("al_maw|%s|%s" % [half_w, tooth], func() -> Mesh:
		var roots := PackedVector3Array()
		var dirs := PackedVector3Array()
		for i in 9:
			var a := lerpf(-1.2, 1.2, i / 8.0)
			roots.append(Vector3(sin(a) * half_w, 0.0, -cos(a) * half_w * 0.45))
			dirs.append(Vector3(sin(a) * 0.2, -1.0, -0.35))
		return Kit.bristles(roots, dirs, tooth, half_w * 0.09)), "tooth", Transform3D(Basis.IDENTITY, at))


## Flared hood on the neck: a fan of spines behind the head over a thin
## ribbed plate, like the reference's spiked neck.
static func hood(b: Object, bone: int, at: Vector3, w: float) -> void:
	b.add(bone, I._cached("al_hood|%s" % w, func() -> Mesh:
		var parts := [[Kit.ellipsoid(Vector3(w, w * 0.75, w * 0.12), func(t: float) -> float: return 0.85 + 0.15 * sin(t * PI * 7.0),
				0.6, 8, 14), Transform3D(Basis(Vector3.RIGHT, -0.5), Vector3(0, w * 0.35, 0))]]
		var roots := PackedVector3Array()
		var dirs := PackedVector3Array()
		for i in 7:
			var a := lerpf(-1.3, 1.3, i / 6.0)
			roots.append(Vector3(sin(a) * w * 0.9, w * 0.3 + cos(a) * w * 0.55, w * 0.1))
			dirs.append(Vector3(sin(a), cos(a) + 0.3, 0.5))
		parts.append([Kit.bristles(roots, dirs, w * 0.9, w * 0.1)])
		return Kit.merge(parts)), "armor", Transform3D(Basis.IDENTITY, at))


## Segment spikes along the abdomen top and flanks, swept back.
static func spine_row(b: Object, bone: int, c: Vector3, r: Vector3, g := 1.0) -> void:
	b.add(bone, I._cached("al_spines|%s|%s" % [r, g], func() -> Mesh:
		var roots := PackedVector3Array()
		var dirs := PackedVector3Array()
		for i in 5:
			var u := lerpf(-0.6, 0.6, i / 4.0)
			var ring := sqrt(1.0 - u * u)
			roots.append(Vector3(0, r.y * ring * 0.97, u * r.z))
			dirs.append(Vector3(0, 1.0, 0.6))
			for sx in [-1.0, 1.0]:
				roots.append(Vector3(sx * r.x * ring * 0.8, r.y * ring * 0.55, u * r.z))
				dirs.append(Vector3(sx, 0.6, 0.5))
		return Kit.bristles(roots, dirs, r.y * 0.45 * g, r.x * 0.07)), "dark", Transform3D(Basis.IDENTITY, c))


## Role sac on the abdomen: one big sac on top (acid adds drips under it,
## fire adds ember beads), or two heavy hanging sacs (oil, mud).
static func role_sac(b: Object, bone: int, c: Vector3, r: Vector3, role: String) -> void:
	if not SAC_COLORS.has(role):
		return
	b.add(bone, I._cached("al_sac|%s|%s" % [r, role], func() -> Mesh:
		var parts := []
		if role == "oil" or role == "mud":
			for sx in [-1.0, 1.0]:
				parts.append([Kit.ellipsoid(Vector3(r.x * 0.42, r.y * 0.5, r.z * 0.45), Callable(), 0.6, 10, 12),
					Transform3D(Basis.IDENTITY, Vector3(sx * r.x * 0.85, -r.y * 0.35, r.z * 0.1))])
			return Kit.merge(parts)
		var sr := Vector3(r.x * 0.5, r.y * 0.45, r.z * 0.4) * (1.2 if role == "heal" else 1.0)
		var top := Vector3(0, r.y * 0.85, r.z * 0.25)
		parts.append([Kit.ellipsoid(sr, Callable(), 0.7, 12, 14), Transform3D(Basis.IDENTITY, top)])
		if role == "acid":
			for i in 3:
				var p := Vector3((i - 1) * r.x * 0.5, -r.y * 0.95, r.z * (0.2 + i * 0.25))
				parts.append([Kit.ellipsoid(Vector3(r.x, r.y * 2.2, r.x) * 0.09, Callable(), 0.9, 6, 8), Transform3D(Basis.IDENTITY, p)])
		elif role == "fire":
			for i in 5:
				var a := i * 1.3
				parts.append([Kit.ellipsoid(Vector3.ONE * r.x * 0.08, Callable(), 1.0, 5, 6),
					Transform3D(Basis.IDENTITY, top + Vector3(cos(a) * sr.x * 0.9, sr.y * 0.7, sin(a) * sr.z * 0.9))])
		return Kit.merge(parts)), "role_sac", Transform3D(Basis.IDENTITY, c))
