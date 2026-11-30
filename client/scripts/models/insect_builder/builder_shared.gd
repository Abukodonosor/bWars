## Caches, rig instancing and shared mesh helpers for insect_builder.gd.
extends RefCounted

const Kit := preload("res://scripts/models/mesh_kit.gd")
const Mat := preload("res://scripts/models/chitin_materials.gd")
const Rig := preload("res://scripts/models/insect_rig.gd")
const SkinB := preload("res://scripts/models/skin_builder.gd")

static var _meshes: Dictionary = {}
static var _templates: Dictionary = {}

const EYE_DARK := Color(0.02, 0.02, 0.025)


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
