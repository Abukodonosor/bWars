## Shared helpers for the unit anatomies (ant_anatomy.gd, spider_anatomy.gd,
## beetle_anatomy.gd, leech_anatomy.gd, flyer_builder.gd): materials, legs,
## skinning, wings, veil and the geometry caches.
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
	# Glossy PBR chitin with bright specular edges (reference image).
	var p := {"roughness": 0.4, "clearcoat": 0.85, "clearcoat_roughness": 0.1, "specular": 0.55,
		"rim": 0.32, "rim_tint": 0.55, "mottling": 0.07, "mottle_scale": 16.0, "paint_gradient": 0.22,
		"pitting": 0.35, "pit_scale": 75.0, "team_plate_mix": 0.72, "skinned": true, "outline": 0.8}
	p.merge(extra, true)
	return Mat.chitin(c, team, 0.0, p)


static func _eye(team: Color, glint := 0.0, extra := {}) -> ShaderMaterial:
	return Mat.chitin(EYE_DARK, team, 0.0, extra.merged({"roughness": 0.12, "clearcoat": 1.0, "clearcoat_roughness": 0.03,
		"specular": 1.0, "rim": 0.35, "rim_tint": 0.1, "mottling": 0.0, "facets": 0.8, "facet_scale": 150.0,
		"paint_gradient": 0.0, "pitting": 0.0, "skinned": true, "emission_color": team, "fresnel_glow": glint,
		"team_glow": "emission" if glint > 0.0 else ""}))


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
## swollen into the club. `al` scales the length (long-antennaed runners).
static func _funiculus(sx: float, al := 1.0) -> ArrayMesh:
	var parts := []
	var p := Vector3.ZERO
	var dir := Vector3(sx * 0.2, 0.05, -1.0).normalized()
	for i in 10:
		var club := i >= 7
		var seg_len := (0.034 if club else 0.026) * al
		var r := 0.013 if club else 0.0095
		var a := p
		dir = (dir + Vector3(0, -0.06, 0)).normalized()
		p = a + dir * seg_len
		parts.append([Kit.ellipsoid(Vector3(r, r, seg_len * 0.6), Callable(), 0.8, 5, 7),
			Transform3D(Basis.looking_at(-(p - a).normalized()), a.lerp(p, 0.5))])
	return Kit.merge(parts)


## Cache key from the geometry-relevant spec entries.
static func shape_key(spec: Dictionary, keys: Array) -> String:
	var out := ""
	for k: String in keys:
		if spec.has(k):
			out += "%s=%s;" % [k, spec[k]]
	return out


## Wings riding the Body bone (queens: stubs or folded wings). Separate nodes
## because the wing shader needs unskinned local positions; static, so the
## rig does not flap them.
static func add_body_wings(rig: Rig, tmpl: Dictionary, mat: Material) -> void:
	var ws: Dictionary = tmpl.get("wing_spec", {})
	if ws.is_empty():
		return
	var Flyers: GDScript = load("res://scripts/models/flyer_builder.gd")
	var mount := BoneAttachment3D.new()
	mount.name = "WingMount"
	rig.skeleton.add_child(mount)
	mount.bone_name = "Body"
	for sx in [-1.0, 1.0]:
		for k in 2:
			var length: float = ws.length * (1.0 if k == 0 else 0.75)
			var mesh := _cached("bodywing|%s|%s" % [length, ws.width], func() -> Mesh: return Flyers.call("_wing_mesh", length, ws.width))
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var yaw: float = (-ws.yaw - k * 0.15) if sx > 0.0 else (PI + ws.yaw + k * 0.15)
			mi.transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, ws.lift), ws.at + Vector3(sx * 0.04, k * 0.005, k * 0.05))
			mount.add_child(mi)


## Silk veil (the Matriarch): a translucent web sheet draped from the head
## back over the body, riding the Head bone.
static func add_veil(rig: Rig, tmpl: Dictionary) -> void:
	var BK: GDScript = load("res://scripts/models/buildings/building_kit.gd")
	var mount := BoneAttachment3D.new()
	mount.name = "VeilMount"
	rig.skeleton.add_child(mount)
	mount.bone_name = "Head"
	var mi := MeshInstance3D.new()
	mi.mesh = _cached("veil", func() -> Mesh: return BK.call("web_sheet", 0.04, 0.0, 0.42, -0.18, 9))
	mi.material_override = BK.call("silk_sheet")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.transform = Transform3D(Basis.from_scale(Vector3(0.9, 0.8, 1.3)), Vector3(0, 0.13, 0.12))
	mount.add_child(mi)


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
	# Each evolution tier stands a little taller (tier_finish.gd).
	var tier_size: float = [1.0, 1.0, 1.05, 1.1][clampi(int(spec.get("tier", 1)), 1, 3)]
	root.scale = Vector3.ONE * float(spec.get("scale", 1.0)) * tier_size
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
