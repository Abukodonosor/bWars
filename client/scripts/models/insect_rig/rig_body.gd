## Hit, death, level of detail and the statue mesh for insect_rig.gd.
extends "res://scripts/models/insect_rig/rig_motion.gd"



## `from_dir`: world direction the blow came FROM (attacker -> victim reversed
## is fine too, only the axis matters for the flinch). Zero = no direction.
func hit(from_dir := Vector3.ZERO, strength := 1.0) -> void:
	var xb := global_basis if is_inside_tree() else basis
	var d := xb.inverse() * from_dir if from_dir != Vector3.ZERO else Vector3.ZERO
	d.y = 0.0
	_hit_dir = -d.normalized() * clampf(strength, 0.2, 1.5) if d.length() > 0.001 else Vector3.ZERO
	_hit = 1.0
	_flash = maxf(_flash, 0.8 * clampf(strength, 0.4, 1.0))


func is_dead() -> bool:
	return _dead


## Starts the death animation. Returns how long until the caller may free it.
func die() -> float:
	if _dead:
		return maxf(3.4 - _death_t, 0.1)
	if lod != Lod.FULL:
		# A frozen far statue must come back to play its death.
		set_lod(Lod.FULL)
	_dead = true
	_death_t = 0.0
	var r := randf()
	# Dead insects often end on their backs, legs curled: the iconic pose.
	_death_roll = (PI * 0.92 if r < 0.4 else randf_range(0.9, 1.5)) * (1.0 if randf() < 0.5 else -1.0)
	_death_y0 = position.y
	_fall_v = 0.0
	return 3.4


## Level of detail, set by the client's LOD manager (entity_views.gd):
## FULL poses every frame, HALF every other frame, STATUE and HIDDEN stop
## processing entirely (a far unit is drawn as an instanced statue, an
## off-screen one not at all). Tools without a manager stay at FULL.
enum Lod { FULL, HALF, STATUE, HIDDEN }
var lod := Lod.FULL
var _skip_acc := 0.0
var _frame := 0


func set_lod(level: int) -> void:
	if level == lod or _dead:
		return
	var was_frozen := lod >= Lod.STATUE
	lod = level as Lod
	var frozen := level >= Lod.STATUE
	set_process(not frozen)
	if mesh != null:
		mesh.visible = level != Lod.STATUE
	if was_frozen and not frozen:
		# Back from a freeze: forget the stale previous transform and re-plant
		# the feet under the body instead of dragging them across the map.
		_has_prev = false
		_skip_acc = 0.0
		for leg in legs:
			leg.foot = leg.rest_foot
			leg.lift = leg.rest_foot
			leg.swinging = false


func _process(delta: float) -> void:
	_skip_acc += delta
	_frame += 1
	if lod == Lod.HALF and _frame % 2 == 0 and not _dead:
		return
	delta = _skip_acc
	_skip_acc = 0.0
	if auto_speed:
		var xf := global_transform
		if _has_prev:
			_ground_delta = xf.affine_inverse() * _prev_xf
		_prev_xf = xf
		_has_prev = true
	_pose(delta)


## Static mesh of this model standing at rest (legs planted), built once per
## template from the bone poses: far units are drawn as instanced statues of
## it, no skinning and no animation. Cached in the template dictionary.
func statue_mesh() -> ArrayMesh:
	var tmpl: Dictionary = get_meta("template", {})
	if tmpl.is_empty() or skeleton == null:
		return null
	if tmpl.has("statue"):
		return tmpl.statue
	# Pose at rest: run the rig once with no motion so the legs solve IK.
	var keep_dead := _dead
	_pose(0.0)
	var n := skeleton.get_bone_count()
	var pose_g: Array[Transform3D] = []
	var rest_g: Array[Transform3D] = []
	pose_g.resize(n)
	rest_g.resize(n)
	for i in n:
		var parent := skeleton.get_bone_parent(i)
		var pl := skeleton.get_bone_pose(i)
		var rl := skeleton.get_bone_rest(i)
		pose_g[i] = pl if parent < 0 else pose_g[parent] * pl
		rest_g[i] = rl if parent < 0 else rest_g[parent] * rl
	var skinning: Array[Transform3D] = []
	skinning.resize(n)
	for i in n:
		skinning[i] = pose_g[i] * rest_g[i].affine_inverse()
	var src: ArrayMesh = mesh.mesh
	var out := ArrayMesh.new()
	for s in src.get_surface_count():
		var arrays := src.surface_get_arrays(s)
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var nr: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		for k in v.size():
			var xf := skinning[bones[k * 4]]
			v[k] = xf * v[k]
			nr[k] = (xf.basis * nr[k]).normalized()
		arrays[Mesh.ARRAY_VERTEX] = v
		arrays[Mesh.ARRAY_NORMAL] = nr
		arrays[Mesh.ARRAY_BONES] = null
		arrays[Mesh.ARRAY_WEIGHTS] = null
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
				Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		out.surface_set_name(s, src.surface_get_name(s))
	_dead = keep_dead
	tmpl.statue = out
	return out


## Statue mesh with this unit's (team) materials baked into its surfaces, so
## one MultiMesh can draw every far unit of the same type and team.
func statue_for_team() -> ArrayMesh:
	var base := statue_mesh()
	if base == null:
		return null
	var tmpl: Dictionary = get_meta("template")
	if not tmpl.has("statues_by_mats"):
		tmpl.statues_by_mats = {}
	var key := ""
	for s in mesh.mesh.get_surface_count():
		var m := mesh.get_surface_override_material(s)
		key += str(m.get_rid().get_id() if m != null else 0) + ","
	if not tmpl.statues_by_mats.has(key):
		var copy := base.duplicate() as ArrayMesh
		for s in copy.get_surface_count():
			copy.surface_set_material(s, mesh.get_surface_override_material(s))
		tmpl.statues_by_mats[key] = copy
	return tmpl.statues_by_mats[key]
