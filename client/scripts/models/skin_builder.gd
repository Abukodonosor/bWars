## Assembles a model as ONE skinned mesh on a Skeleton3D: every rigid part is
## bound 100% to one bone and parts sharing a material role share a surface.
##
## Why: a realistic ant is ~60 parts (segmented legs, antennae beads, plates).
## As separate MeshInstances that is 60 draw calls (x2 with shadows) per ant;
## skinned it is one call per material role (~5), and posing bones is cheaper
## than moving nodes. Geometry is built once per model key and cached; each
## instance only creates a skeleton and assigns its team's materials.
##
## Usage (inside a builder):
##   var b := SkinBuilder.new()
##   var body := b.bone("Body", 0, Transform3D(Basis(), Vector3(0, 0.3, 0)))
##   b.add(body, mesh, "chitin")             # part in bone space
##   var tmpl := b.commit()                  # cache this per key
##   var skel := SkinBuilder.instance(tmpl, {"chitin": mat})
extends RefCounted

var names := PackedStringArray()
var parents := PackedInt32Array()
var rests: Array[Transform3D] = []
var _globals: Array[Transform3D] = []
## role -> {"v", "n", "c", "b", "w", "i"} packed arrays
var _surfaces := {}
var _roles: Array[String] = []


func _init() -> void:
	# Bone 0 is the model origin, so every other bone has a parent.
	bone("Root", -1, Transform3D.IDENTITY)


## Adds a bone; `rest` is relative to the parent bone. Returns its index.
func bone(bone_name: String, parent: int, rest: Transform3D) -> int:
	# Skeleton3D needs unique names: Femur, Femur2, Femur3...
	var unique := bone_name
	var k := 2
	while names.has(unique):
		unique = "%s%d" % [bone_name, k]
		k += 1
	names.append(unique)
	parents.append(parent)
	rests.append(rest)
	_globals.append(rest if parent < 0 else _globals[parent] * rest)
	return names.size() - 1


func global_rest(idx: int) -> Transform3D:
	return _globals[idx]


## Binds `mesh` (surface 0, in bone space after `xform`) rigidly to `bone_idx`.
func add(bone_idx: int, mesh: Mesh, role: String, xform := Transform3D.IDENTITY) -> void:
	if not _surfaces.has(role):
		_surfaces[role] = {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(),
			"b": PackedInt32Array(), "w": PackedFloat32Array(), "i": PackedInt32Array(),
			"p": PackedFloat32Array()}
		_roles.append(role)
	var s: Dictionary = _surfaces[role]
	var to_model := _globals[bone_idx] * xform
	var nb := to_model.basis.inverse().transposed()
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var cols: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var idx: Variant = arrays[Mesh.ARRAY_INDEX]
	var v: PackedVector3Array = s.v
	var n: PackedVector3Array = s.n
	var c: PackedColorArray = s.c
	var bb: PackedInt32Array = s.b
	var ww: PackedFloat32Array = s.w
	var ii: PackedInt32Array = s.i
	var pp: PackedFloat32Array = s.p
	# Weld: the kit emits unindexed triangles (6 verts per quad); sharing equal
	# vertices cuts skinning work ~5x and lets LOD generation collapse edges.
	var remap_ := PackedInt32Array()
	remap_.resize(verts.size())
	var seen := {}
	for k in verts.size():
		var nk: Vector3 = norms[k] if k < norms.size() else Vector3.UP
		var ck: Color = cols[k] if k < cols.size() else Color(1, 1, 1)
		var key := Vector4i(roundi(verts[k].x * 20000.0), roundi(verts[k].y * 20000.0), roundi(verts[k].z * 20000.0),
				roundi(nk.x * 50.0) * 10000 + roundi(nk.y * 50.0) * 100 + roundi(nk.z * 50.0) + roundi(ck.g * 4.0) * 1000000)
		var at: int = seen.get(key, -1)
		if at < 0:
			at = v.size()
			seen[key] = at
			v.append(to_model * verts[k])
			n.append((nb * nk).normalized())
			c.append(ck)
			bb.append_array([bone_idx, 0, 0, 0])
			ww.append_array([1.0, 0.0, 0.0, 0.0])
			# Part-space position for the shader's procedural detail: skinned
			# VERTEX is already posed, so patterns would swim on moving limbs.
			var lp := xform * verts[k]
			pp.append_array([lp.x, lp.y, lp.z])
		remap_[k] = at
	if idx is PackedInt32Array and not (idx as PackedInt32Array).is_empty():
		for k: int in idx:
			ii.append(remap_[k])
	else:
		for k in verts.size():
			ii.append(remap_[k])
	s.v = v
	s.n = n
	s.c = c
	s.b = bb
	s.w = ww
	s.i = ii
	s.p = pp


## Freezes the geometry into a template dictionary (cache it per model key).
func commit() -> Dictionary:
	# Built through ImporterMesh to get automatic LODs: distant units drop to
	# a fraction of the triangles (Godot picks the LOD by screen size).
	var im := ImporterMesh.new()
	for role in _roles:
		var s: Dictionary = _surfaces[role]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = s.v
		arrays[Mesh.ARRAY_NORMAL] = s.n
		arrays[Mesh.ARRAY_COLOR] = s.c
		arrays[Mesh.ARRAY_BONES] = s.b
		arrays[Mesh.ARRAY_WEIGHTS] = s.w
		arrays[Mesh.ARRAY_INDEX] = s.i
		arrays[Mesh.ARRAY_CUSTOM0] = s.p
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, null, role,
				Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	im.generate_lods(25.0, 60.0, [])
	var mesh := im.get_mesh()
	var skin := Skin.new()
	for i in names.size():
		skin.add_named_bind(names[i], _globals[i].affine_inverse())
	return {"mesh": mesh, "roles": _roles.duplicate(), "names": names, "parents": parents,
		"rests": rests.duplicate(), "skin": skin}


## A posable copy: Skeleton3D (child of `root`) with the skinned mesh under
## it. `materials` maps role -> Material; roles missing from it render with
## the mesh default. Returns the MeshInstance3D.
static func instance(tmpl: Dictionary, root: Node3D, materials: Dictionary) -> MeshInstance3D:
	var skel := Skeleton3D.new()
	skel.name = "Skeleton"
	var names_: PackedStringArray = tmpl.names
	var parents_: PackedInt32Array = tmpl.parents
	var rests_: Array = tmpl.rests
	for i in names_.size():
		skel.add_bone(names_[i])
	for i in names_.size():
		skel.set_bone_parent(i, parents_[i])
		skel.set_bone_rest(i, rests_[i])
		skel.set_bone_pose(i, rests_[i])
	root.add_child(skel)
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = tmpl.mesh
	mi.skin = tmpl.skin
	skel.add_child(mi)
	mi.skeleton = NodePath("..")
	var roles: Array = tmpl.roles
	for s in roles.size():
		if materials.has(roles[s]):
			mi.set_surface_override_material(s, materials[roles[s]])
	# Posed limbs (death roll, rearing) leave the bind-pose box: pad culling.
	mi.extra_cull_margin = 0.6
	return mi
