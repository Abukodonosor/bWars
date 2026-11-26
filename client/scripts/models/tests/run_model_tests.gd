## Headless smoke tests for the procedural models:
##   godot --headless --path client -s res://scripts/models/tests/run_model_tests.gd
## Exits 0 when every check passes. Catches the regressions that matter for
## the client contract: every data id builds, origin sits on the footprint,
## models face -Z, air flag, team recolour and animation stepping.
extends SceneTree

const Registry := preload("res://scripts/models/model_registry.gd")
const Library := preload("res://scripts/models/model_library.gd")

## Override with MODEL_TEST_DATA=/path/to/data to check another branch's data
## (e.g. the data owner's worktree) without copying it here.
const DATA_SUBDIRS := ["units", "buildings", "heroes"]

var _fails: Array[String] = []


class ErrorCounter extends Logger:
	var count := 0
	var last := ""

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, _error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		count += 1
		last = "%s (%s:%d in %s)" % [rationale if rationale else code, file, line, function]


func _init() -> void:
	var errors := ErrorCounter.new()
	OS.add_logger(errors)
	_test_lazy_loading()
	_test_every_data_id_has_model()
	_test_models_sit_on_ground_and_face_forward()
	_test_air_flag()
	_test_team_recolour()
	_test_animation_steps()
	_test_feet_stay_planted()
	_test_buildings_distinct()
	_test_building_stages()
	_test_warm_up_caches_geometry()
	_test_primitive_winding()
	_test_units_distinct()
	_test_attack_animations_distinct()
	_test_attack_poses_read_from_afar()
	_test_lunge_peaks_on_hit_event()
	_test_worker_animations()
	_test_orientation_conventions()
	_test_tiers_and_mutations_visible()
	_test_team_plates_face_up()
	_test_library_returns_null_for_unknown()
	(load("res://scripts/models/tests/extra_model_tests.gd") as GDScript).call("run", _fails)
	if errors.count > 0:
		_fails.append("engine/script errors: %d, last: %s" % [errors.count, errors.last])
	for f in _fails:
		print("  FAIL  ", f)
	print("model tests: %s" % ("ok" if _fails.is_empty() else "%d failed" % _fails.size()))
	quit(0 if _fails.is_empty() else 1)


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_fails.append(msg)


## Must run first: building one ant loads only that model's script.
func _test_lazy_loading() -> void:
	_check(Registry.loaded_scripts().is_empty(), "registry preloaded scripts: %s" % Registry.loaded_scripts())
	var n := Registry.build("ant_worker", Color.RED)
	n.free()
	var loaded := Registry.loaded_scripts()
	_check(loaded.size() == 1 and loaded[0].ends_with("units/ant_worker.gd"), "ant_worker loaded more: %s" % loaded)
	for path in loaded:
		_check(not path.contains("spider") and not path.contains("bee"), "ant build loaded %s" % path)


func _test_every_data_id_has_model() -> void:
	var root := OS.get_environment("MODEL_TEST_DATA")
	if root == "":
		root = ProjectSettings.globalize_path("res://../data")
	for sub in DATA_SUBDIRS:
		for path in _json_files(root.path_join(sub)):
			var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
			if d is Dictionary and d.has("id"):
				_check(Registry.has_model(d.id), "no model for data id %s" % d.id)
	for id in ["food_node", "minerals_node"]:
		_check(Registry.has_model(id), "no model for resource %s" % id)


func _test_models_sit_on_ground_and_face_forward() -> void:
	for id in Registry.all_ids():
		var n := Registry.build(id, Color.RED)
		var box := _aabb(n, Transform3D.IDENTITY)
		_check(box.position.y > -0.1, "%s dips below ground (min y %.2f)" % [id, box.position.y])
		_check(absf(box.get_center().x) < 0.35 * maxf(box.size.x, 1.0),
				"%s not centred on origin (x %.2f)" % [id, box.get_center().x])
		var head := n.find_child("Head", true, false) as Node3D
		if head:
			_check(_local_pos(n, head).z < 0.0, "%s head not toward -Z" % id)
		var skel := n.find_child("Skeleton", true, false) as Skeleton3D
		if skel and skel.find_bone("Head") >= 0:
			_check(skel.get_bone_global_rest(skel.find_bone("Head")).origin.z < 0.0, "%s head not toward -Z" % id)
		n.free()


func _test_air_flag() -> void:
	_check(Registry.is_air("bee_worker") and Registry.is_air("bee_fighter"), "bees must be air")
	_check(not Registry.is_air("ant_worker"), "ants are ground units")
	var bee := Registry.build("bee_worker", Color.BLUE)
	_check(bee.get_meta("air", false), "bee node lacks air meta")
	# Client owns flight height and the shadow: the model sits on its origin.
	_check(bee.find_child("ShadowBlob", true, false) == null, "flyer must not bake a shadow")
	for t in 20:
		bee.call("_pose", 0.13)
		var box := _aabb(bee, Transform3D.IDENTITY)
		_check(box.position.y > -0.02, "flyer dips below origin while hovering (%.2f)" % box.position.y)
		_check(box.position.y < 0.25, "flyer floats above its origin (%.2f)" % box.position.y)
	bee.free()


func _test_team_recolour() -> void:
	var n := Registry.build("ant_soldier", Color.RED)
	_check(n.has_method("set_team_color"), "unit lacks set_team_color")
	n.set_team_color(Color.GREEN)
	var found := false
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var inst := mi as MeshInstance3D
		var mats: Array = [inst.material_override]
		for s in inst.mesh.get_surface_count():
			mats.append(inst.get_surface_override_material(s))
		for mat in mats:
			var m := mat as ShaderMaterial
			var pm: Dictionary = m.get_meta("params", {}) if m else {}
			if float(pm.get("team_mix", 0.0)) > 0.5 or float(pm.get("team_plate_mix", 0.0)) > 0.5:
				found = true
				_check(m.get_shader_parameter("team_color") == Color.GREEN, "team part not recoloured")
	_check(found, "soldier has no team-coloured parts")
	n.free()
	var hive := Registry.build("ant_hive", Color.RED)
	_check(hive.has_method("set_team_color"), "building lacks set_team_color")
	hive.free()


func _test_animation_steps() -> void:
	for id in ["ant_worker", "spider_trapdoor", "bee_fighter"]:
		var n := Registry.build(id, Color.RED)
		n.set("auto_speed", false)
		var skel := n.find_child("Skeleton", true, false) as Skeleton3D
		_check(skel != null, "%s has no skeleton" % id)
		if skel == null:
			n.free()
			continue
		var femur := skel.find_bone("Femur")
		var before := skel.get_bone_pose(femur)
		n.set("move_speed", 1.5)
		for i in 30:
			n.call("_pose", 1.0 / 60.0)
		_check(not skel.get_bone_pose(femur).is_equal_approx(before), "%s legs did not move" % id)
		for kind in ["melee", "ranged"]:
			n.call("set_windup", 1.0, kind)
			n.call("_pose", 0.3)
			n.call("strike", kind)
			n.call("_pose", 0.1)
		n.call("hit", Vector3.RIGHT, 1.0)
		n.call("_pose", 0.1)
		var t: float = n.call("die")
		_check(t > 0.5 and t < 6.0, "%s death time %.2f" % [id, t])
		for i in 40:
			n.call("_pose", 0.1)
		n.free()


## Planted feet: walking on the treadmill, a foot in stance must move with
## the ground (backwards at walk speed), never skate forward.
func _test_feet_stay_planted() -> void:
	var n := Registry.build("ant_worker", Color.RED)
	n.set("auto_speed", false)
	n.set("move_speed", 0.6)
	for i in 20:
		n.call("_pose", 1.0 / 60.0)
	var legs: Array = n.get("legs")
	for leg in legs:
		if leg.swinging:
			continue
		var before: Vector3 = leg.foot
		n.call("_pose", 1.0 / 60.0)
		if not leg.swinging:
			var dz: float = leg.foot.z - before.z
			_check(absf(dz - 0.6 / 60.0) < 0.002, "stance foot slid (dz %.4f)" % dz)
			_check(absf(leg.foot.y) < 0.01, "stance foot off the ground (y %.3f)" % leg.foot.y)
		break
	# Stopping settles every foot onto the ground.
	n.set("move_speed", 0.0)
	for i in 90:
		n.call("_pose", 1.0 / 60.0)
	for leg in legs:
		_check(absf(leg.foot.y) < 0.01, "foot left in the air after stopping (y %.3f)" % leg.foot.y)
	n.free()


## Every building id in data has its OWN model: its own script file (no two
## ids share one), resolved through the same path the game uses
## (ModelFactory -> model_library -> registry) without falling back to a
## placeholder, with the construction-stage API, and no two buildings with
## near-identical bounds (every axis within 5%). Checked for the base look and
## for red ants (scorched clay), the species the player builds with.
func _test_buildings_distinct() -> void:
	var MF: GDScript = load("res://scripts/model_factory.gd")
	var ids := _data_ids("buildings")
	_check(ids.size() >= 26, "expected the 26 catalog buildings in data (got %d)" % ids.size())
	var scripts := {}
	for id in ids:
		_check(Registry.BUILDINGS.has(id) or Registry.Extra.BUILDINGS.has(id), "building %s has no model entry" % id)
		var path: String = Registry.BUILDING_DIR % id
		_check(ResourceLoader.exists(path), "building %s has no model file %s" % [id, path])
		_check(not scripts.has(path), "%s and %s share the model script %s" % [id, scripts.get(path, ""), path])
		scripts[path] = id
	for species in ["", "red_ants"]:
		var boxes := {}
		for id in ids:
			var n: Node3D = MF.call("create", id, MF.Category.BUILDING, Color.RED, 2.0, false, 0.0, species)
			_check(not n.name.begins_with("Placeholder"), "%s (%s) fell back to a placeholder in the game path" % [id, species])
			_check(n.has_method("set_construction"), "%s has no construction stages" % id)
			if n.has_method("set_construction"):
				n.call("set_construction", 0.1)
				n.call("set_construction", 1.0)
			# The finished body only: the hidden scaffold is the same per faction.
			var body := n.find_child("Body", false, false) as Node3D
			boxes[id] = _aabb(body if body != null else n, Transform3D.IDENTITY).size * float(Registry.BUILDINGS.get(id, Registry.Extra.BUILDINGS.get(id, 1.0)))
			n.free()
		var keys: Array = boxes.keys()
		for i in keys.size():
			for j in range(i + 1, keys.size()):
				var a: Vector3 = boxes[keys[i]]
				var b: Vector3 = boxes[keys[j]]
				var same := true
				for axis in 3:
					if absf(a[axis] - b[axis]) > 0.05 * maxf(a[axis], b[axis]):
						same = false
				_check(not same, "%s and %s have near-identical bounds (%s vs %s, %s)" % [keys[i], keys[j], a, b, species])


## Ids of every data/<kind> json (recursive).
func _data_ids(kind: String) -> PackedStringArray:
	var root := OS.get_environment("MODEL_TEST_DATA")
	if root == "":
		root = ProjectSettings.globalize_path("res://../data")
	var out := PackedStringArray()
	for path in _json_files(root.path_join(kind)):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if d is Dictionary and d.has("id"):
			out.append(str(d.id))
	return out


func _test_building_stages() -> void:
	for id in ["ant_hive", "spider_nest", "ant_chitin_forge", "ant_spitter_mound", "spider_web_trap", "bee_hive"]:
		var n := Registry.build(id, Color.RED)
		_check(n.has_method("set_construction") and n.has_method("set_damage"), "%s lacks stage API" % id)
		var scaffold := n.find_child("Scaffold", false, false) as Node3D
		var body := n.find_child("Body", false, false) as Node3D
		_check(scaffold != null and scaffold.get_child_count() > 0, "%s has no scaffold" % id)
		n.call("set_construction", 0.1)
		_check(scaffold.visible and body.scale.y < 0.3, "%s scaffold stage wrong" % id)
		n.call("set_construction", 1.0)
		_check(not scaffold.visible and is_equal_approx(body.scale.y, 1.0), "%s not finished at 1.0" % id)
		n.call("set_damage", 0.8)
		_check(is_equal_approx(n.call("damage"), 0.8), "%s damage not stored" % id)
		n.free()


## warm_up() must leave the shape template cached so the first real spawn
## of that type is cheap (no mesh building mid-fight).
func _test_warm_up_caches_geometry() -> void:
	var Insects: GDScript = load("res://scripts/models/insect_builder.gd")
	var templates: Dictionary = Insects.get("_templates")
	templates.clear()   # earlier tests built everything; start cold
	Registry.warm_up("spider_widow")
	_check(templates.size() == 1, "warm_up did not cache the widow template (%d)" % templates.size())
	var t := Time.get_ticks_usec()
	var n := Registry.build("spider_widow", Color.RED)
	var ms := (Time.get_ticks_usec() - t) / 1000.0
	_check(ms < 40.0, "build after warm_up still slow (%.1f ms)" % ms)
	n.free()


## Regression: ellipsoids (heads, abdomens, eyes, eggs) were built inside-out,
## so back-face culling showed their inner far half and painted tops were
## hidden. Every primitive's clockwise front face must agree with its normal,
## and closed solids must point outward.
func _test_primitive_winding() -> void:
	var K: GDScript = load("res://scripts/models/mesh_kit.gd")
	var B: GDScript = load("res://scripts/models/buildings/building_kit.gd")
	var F: GDScript = load("res://scripts/models/flyer_builder.gd")
	var solids := {
		"ellipsoid": K.call("ellipsoid", Vector3(0.3, 0.2, 0.4)),
		"loft": K.call("loft", PackedVector3Array([Vector3(0, 0, -0.3), Vector3(0, 0.02, 0), Vector3(0, 0, 0.3)]),
				PackedFloat32Array([0.05, 0.1, 0.05]), PackedFloat32Array([0.05, 0.1, 0.05])),
		"lathe": K.call("lathe", PackedVector2Array([Vector2(1, 0), Vector2(0.6, 0.6), Vector2(0, 0.8)])),
		"crystal": K.call("crystal", 0.2, 1.0),
	}
	var surfaces := {
		"tube": K.call("tube", PackedVector3Array([Vector3.ZERO, Vector3(0.5, 0, 0)]), PackedFloat32Array([0.1, 0.1])),
		"comb": B.call("_comb", 1, 0.4, 0.5), "comb_fill": B.call("_comb_fill", 1, 0.4),
		"door": B.call("_half_disc", 0.5, 0.6), "web": B.call("web_sheet", 0.5, 2.0, 2.0, 0.05, 8),
		"leaf": B.call("leaf", 1.0, 0.5), "wing": F.call("_wing_mesh", 0.5, 0.15), "fan": F.call("_fan_mesh", 0.5, -0.5, 1.2),
	}
	for name: String in solids:
		var r := _winding(solids[name])
		_check(r.x > 0.99, "%s front faces disagree with normals (%.0f%%)" % [name, r.x * 100.0])
		_check(r.y > 0.95, "%s normals point inward (%.0f%% outward)" % [name, r.y * 100.0])
	for name: String in surfaces:
		var r := _winding(surfaces[name])
		_check(r.x > 0.99, "%s front faces disagree with normals (%.0f%%)" % [name, r.x * 100.0])


## x: share of non-degenerate triangles whose clockwise front face agrees with
## the stored normals; y: share whose normal points away from the centroid.
static func _winding(m: ArrayMesh) -> Vector2:
	var a := m.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var nr: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var idx := PackedInt32Array()
	if a[Mesh.ARRAY_INDEX] != null:
		idx = a[Mesh.ARRAY_INDEX]
	if idx.is_empty():
		for i in v.size():
			idx.append(i)
	var c := Vector3.ZERO
	for p in v:
		c += p
	c /= maxi(v.size(), 1)
	var agree := 0
	var outward := 0
	var n := 0
	for t in idx.size() / 3:
		var p0 := v[idx[t * 3]]
		var p1 := v[idx[t * 3 + 1]]
		var p2 := v[idx[t * 3 + 2]]
		var fn := (p2 - p0).cross(p1 - p0)
		if fn.length() < 1e-9:
			continue
		n += 1
		var sn := nr[idx[t * 3]] + nr[idx[t * 3 + 1]] + nr[idx[t * 3 + 2]]
		if fn.dot(sn) > 0.0:
			agree += 1
		if sn.dot((p0 + p1 + p2) / 3.0 - c) > 0.0:
			outward += 1
	return Vector2(float(agree) / maxi(n, 1), float(outward) / maxi(n, 1))


## Team armour must sit where the RTS camera looks: the plated surface
## (thorax, gaster or abdomen) shows a fair share of team paint from above.
func _test_team_plates_face_up() -> void:
	for id in ["ant_worker", "spider_spiderling", "bee_worker"]:
		var n := Registry.build(id, Color.RED)
		var mi := n.find_child("Mesh", true, false) as MeshInstance3D
		var best := 0.0
		for s in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(s)
			var nr: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			var col: PackedColorArray = a[Mesh.ARRAY_COLOR]
			var top := 0
			var painted := 0
			for i in nr.size():
				if nr[i].y > 0.5:
					top += 1
					if col[i].g < 0.35:
						painted += 1
			best = maxf(best, float(painted) / maxi(top, 1))
		_check(best > 0.08, "%s team plates barely visible from above (best %.0f%%)" % [id, best * 100.0])
		n.free()


## Every unit (and species variant) is its own model, not a recolour or a
## scaled copy. Compared at model scale 1, per body part (each material
## surface: thorax, head, gaster/abdomen, legs, armour...), two units count as
## near-identical when they have the same parts, every part's bounding box
## is within 6% on each axis AND the vertex counts are within 3%.
const SPECIES_VARIANTS := ["ant_worker@red_ants", "ant_worker@yellow_ants", "ant_soldier@red_ants",
	"ant_soldier@yellow_ants"]


func _test_units_distinct() -> void:
	var sigs := {}
	var ids: Array = Array(Registry.UNIT_IDS) + SPECIES_VARIANTS
	for entry: String in ids:
		var parts := entry.split("@")
		var n := Registry.build(parts[0], Color.RED, parts[1] if parts.size() > 1 else "")
		var mi := n.find_child("Mesh", true, false) as MeshInstance3D
		if mi == null:
			_fails.append("%s has no skinned mesh" % entry)
			n.free()
			continue
		var verts := 0
		for si in mi.mesh.get_surface_count():
			verts += (mi.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		var boxes := {}
		for si in mi.mesh.get_surface_count():
			var v: PackedVector3Array = mi.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]
			var box := AABB(v[0], Vector3.ZERO)
			for p in v:
				box = box.expand(p)
			boxes[mi.mesh.surface_get_name(si)] = box.size
		sigs[entry] = {"parts": boxes, "verts": verts}
		n.free()
	var keys: Array = sigs.keys()
	for i in keys.size():
		for j in range(i + 1, keys.size()):
			var a: Dictionary = sigs[keys[i]]
			var b: Dictionary = sigs[keys[j]]
			var same_parts: bool = (a.parts as Dictionary).keys() == (b.parts as Dictionary).keys()
			if same_parts:
				for part: String in a.parts:
					var sa: Vector3 = a.parts[part]
					var sb: Vector3 = b.parts[part]
					for axis in 3:
						if absf(sa[axis] - sb[axis]) > 0.06 * maxf(sa[axis], sb[axis]):
							same_parts = false
			var same_verts := absf(a.verts - b.verts) <= 0.03 * maxf(a.verts, b.verts)
			_check(not (same_parts and same_verts), "%s and %s are near-identical models (%d vs %d verts)" % [keys[i], keys[j],
					a.verts, b.verts])


## Every unit with an attack plays its own attack animation: each unit and
## hero model names one that exists, no two units share one (unless listed
## in AttackAnims.SHARED), the poses differ numerically through windup,
## strike and recovery, and the hooks drive the real rig.
func _test_attack_animations_distinct() -> void:
	var Anims: GDScript = load("res://scripts/models/attack_anims.gd")
	var anims: Dictionary = Anims.get("ANIMS")
	var shared: Dictionary = Anims.get("SHARED")
	var by_anim := {}
	for id: String in Registry.UNIT_IDS:
		var anim := str(Registry.unit_spec(id).get("attack_anim", ""))
		_check(anims.has(anim), "%s has no attack animation (%s)" % [id, anim])
		if by_anim.has(anim) and not shared.has(anim):
			_fails.append("%s and %s share the attack animation %s" % [id, by_anim[anim], anim])
		by_anim[anim] = id
	for id in _data_ids("units"):
		_check(Registry.UNIT_IDS.has(id) or Registry.Extra.has_model(id), "data unit %s has no model / attack animation" % id)
	# Pose signatures at windup, mid-strike, the damage frame and mid-recovery.
	var sig := {}
	for anim: String in anims:
		var vec := PackedFloat32Array()
		for sample in [[1.0, 0.0, 0.0], [1.0, 0.5, 0.0], [0.0, 1.0, 0.0], [0.0, 1.0, 0.5]]:
			var p = Anims.AttackPose.new()
			Anims.call("pose", anim, sample[0], sample[1], sample[2], p)
			vec.append_array(p.signature())
		sig[anim] = vec
	var keys: Array = sig.keys()
	for i in keys.size():
		var a: PackedFloat32Array = sig[keys[i]]
		var moves := 0.0
		for v in a:
			moves += absf(v)
		_check(moves > 0.2, "%s barely moves" % keys[i])
		for j in range(i + 1, keys.size()):
			var b: PackedFloat32Array = sig[keys[j]]
			var dist := 0.0
			for k in a.size():
				dist += absf(a[k] - b[k])
			_check(dist > 0.15, "%s and %s animate almost the same (%.3f)" % [keys[i], keys[j], dist])
	# Hooks on real rigs: the wind-up and the strike move the body bone.
	for id in ["ant_soldier", "spider_giant_tarantula", "bee_fighter", "hero_queen_ant_apex"]:
		var n := Registry.build(id, Color.RED)
		n.set("auto_speed", false)
		var skel := n.find_child("Skeleton", true, false) as Skeleton3D
		var body := skel.find_bone("Body")
		n.call("_pose", 0.05)
		var rest := skel.get_bone_pose(body)
		n.call("play_attack", "", "windup")
		for k in 20:
			n.call("_pose", 0.05)
		var wound := skel.get_bone_pose(body)
		_check(not wound.is_equal_approx(rest), "%s wind-up does not move the body" % id)
		n.call("play_attack", "", "strike")
		n.call("_pose", 0.08)
		_check(not skel.get_bone_pose(body).is_equal_approx(wound), "%s strike does not move the body" % id)
		_check(float(n.call("attack_impact")) > 0.0, "%s has no impact" % id)
		n.call("play_cast", "test", "start")
		n.call("_pose", 0.3)
		n.call("play_cast", "test", "cast")
		n.call("_pose", 0.3)
		n.free()


## Attacks must read from the RTS camera: at the anticipation peak and at the
## strike peak (a timed windup, as the sim drives it) the body bone moves at
## least 0.12 model units or the body/head turns at least 15 degrees from
## idle, for every unit.
func _test_attack_poses_read_from_afar() -> void:
	# Units the data defines without an attack (healers) only gesture.
	var no_attack := {}
	var root := OS.get_environment("MODEL_TEST_DATA")
	if root == "":
		root = ProjectSettings.globalize_path("res://../data")
	for path in _json_files(root.path_join("units")):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if d is Dictionary and not d.has("attack"):
			no_attack[str(d.get("id", ""))] = true
	for id: String in Registry.UNIT_IDS:
		if no_attack.has(id):
			continue
		var n := Registry.build(id, Color.RED)
		n.set("auto_speed", false)
		var skel := n.find_child("Skeleton", true, false) as Skeleton3D
		var body := skel.find_bone("Body")
		var head := skel.find_bone("Head")
		n.call("_pose", 0.1)
		var idle_b := skel.get_bone_pose(body)
		var idle_h := skel.get_bone_global_pose(head)
		for phase in [["anticipation", 0.84], ["strike", 1.0]]:
			n.call("set_windup", phase[1], "", 2.0)
			n.call("_pose", 0.016)
			var b := skel.get_bone_pose(body)
			var h := skel.get_bone_global_pose(head)
			var disp := b.origin.distance_to(idle_b.origin)
			var body_turn := rad_to_deg(b.basis.get_rotation_quaternion().angle_to(idle_b.basis.get_rotation_quaternion()))
			var head_turn := rad_to_deg(h.basis.get_rotation_quaternion().angle_to(idle_h.basis.get_rotation_quaternion()))
			_check(disp >= 0.12 or body_turn >= 15.0 or head_turn >= 15.0,
					"%s %s barely differs from idle (moves %.2f, body %.0f deg, head %.0f deg)" % [id, phase[0], disp, body_turn, head_turn])
		n.call("strike")
		n.call("_pose", 0.016)
		n.free()


## The hit lands on the sim's hit event: over a timed windup the lunge is
## furthest forward at its very end (the attack_hit frame), not before.
func _test_lunge_peaks_on_hit_event() -> void:
	for id in ["ant_soldier", "ant_major", "spider_trapdoor", "spider_giant_tarantula", "hero_queen_ant_hybrid"]:
		var n := Registry.build(id, Color.RED)
		n.set("auto_speed", false)
		var skel := n.find_child("Skeleton", true, false) as Skeleton3D
		var body := skel.find_bone("Body")
		var best_z := INF
		var best_at := 0.0
		for k in 21:
			var amount := k / 20.0
			n.call("set_windup", amount, "melee", 1.5)
			n.call("_pose", 0.0)
			var z := skel.get_bone_pose(body).origin.z
			if z < best_z - 1e-4:
				best_z = z
				best_at = amount
		_check(best_at >= 0.95, "%s lunge peaks at %.0f%% of the windup, not on the hit event" % [id, best_at * 100.0])
		n.free()


## Every worker unit (data tag "worker", plus the bee worker placeholder)
## has gather, build and carry animations; the hooks are callable, work
## moves the rig, and cargo shows and hides.
func _test_worker_animations() -> void:
	var workers := PackedStringArray(["bee_worker"])
	var root := OS.get_environment("MODEL_TEST_DATA")
	if root == "":
		root = ProjectSettings.globalize_path("res://../data")
	for path in _json_files(root.path_join("units")):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if d is Dictionary and (d.get("tags", []) as Array).has("worker"):
			workers.append(str(d.id))
	_check(workers.size() >= 3, "expected the ant and spider workers in data")
	for id in workers:
		var n := Registry.build(id, Color.RED)
		n.set("auto_speed", false)
		for kind in ["gather_minerals", "gather_food", "build", "repair", "drop"]:
			_check(n.has_method("play_work") and bool(n.call("has_work", kind)), "%s has no '%s' work animation" % [id, kind])
		var skel := n.find_child("Skeleton", true, false) as Skeleton3D
		var body := skel.find_bone("Body")
		n.call("_pose", 0.1)
		var rest := skel.get_bone_pose(body)
		n.call("play_work", "build")
		var moved := false
		for k in 30:
			n.call("_pose", 1.0 / 30.0)
			if not skel.get_bone_pose(body).is_equal_approx(rest):
				moved = true
		_check(moved, "%s build animation does not move the body" % id)
		_check(n.call("work_kind") == "build", "%s work kind not kept" % id)
		n.call("play_work", "")
		n.call("set_cargo", "minerals", 5)
		var c: Dictionary = n.call("cargo")
		_check(c.visible and c.kind == "minerals", "%s cargo does not show (%s)" % [id, c])
		n.call("set_cargo", "food", 10)
		_check((n.call("cargo") as Dictionary).visible, "%s food cargo does not show" % id)
		n.call("set_cargo", "", 0)
		_check(not (n.call("cargo") as Dictionary).visible, "%s cargo does not hide" % id)
		n.call("play_work", "drop")
		n.call("_pose", 0.1)
		n.free()
	var hive := Registry.build("ant_hive", Color.RED)
	_check(hive.has_method("set_working"), "buildings lack set_working")
	hive.call("set_working", true)
	_check(bool(hive.call("is_working")), "set_working not kept")
	hive.free()


## Every unit model shares one convention (ModelFactory header): forward
## is -Z. The head sits ahead of the body centre and on the centre line; legs
## come in mirrored left/right pairs ordered front (-Z) to back; walking
## forward moves stance feet backward (+Z) under the body, never sideways;
## and turning left banks the body into the turn (left side down).
func _test_orientation_conventions() -> void:
	for id: String in Registry.UNIT_IDS:
		var n := Registry.build(id, Color.RED)
		var skel := n.find_child("Skeleton", true, false) as Skeleton3D
		var head := skel.find_bone("Head")
		var body := skel.find_bone("Body")
		var hp := skel.get_bone_global_rest(head).origin
		var bp := skel.get_bone_global_rest(body).origin
		_check(hp.z < bp.z - 0.05, "%s head is not ahead (-Z) of the body (head z %.2f, body z %.2f)" % [id, hp.z, bp.z])
		_check(absf(hp.x) < 0.02, "%s head is off the centre line (x %.3f)" % [id, hp.x])
		var legs: Array = n.get("legs")
		for leg in legs:
			var twin = null
			for o in legs:
				if o.pair == leg.pair and o.side == -leg.side:
					twin = o
			_check(twin != null and absf(leg.rest_foot.x + twin.rest_foot.x) < 0.01 and absf(leg.rest_foot.z - twin.rest_foot.z) < 0.01,
					"%s legs not mirrored left/right (pair %d)" % [id, leg.pair])
			_check(signf(leg.rest_foot.x) == signf(leg.side), "%s leg on the wrong side (pair %d)" % [id, leg.pair])
			for o in legs:
				if o.side == leg.side and o.pair == leg.pair + 1:
					_check(o.hip_pos.z > leg.hip_pos.z, "%s legs not ordered front to back (pair %d)" % [id, leg.pair])
		# Gait: walking forward on the treadmill, a planted foot slides +Z only.
		if not legs.is_empty() and not bool(n.get("flying")):
			n.set("auto_speed", false)
			n.set("move_speed", 0.6 * n.scale.x)
			for k in 20:
				n.call("_pose", 1.0 / 60.0)
			for leg in legs:
				if leg.swinging:
					continue
				var before: Vector3 = leg.foot
				n.call("_pose", 1.0 / 60.0)
				if not leg.swinging:
					var step: Vector3 = leg.foot - before
					_check(step.z > 0.0 and absf(step.x) < 0.25 * step.z, "%s feet slide %s, not backward along the body" % [id, step])
				break
		n.free()
	# Banking: a left turn (yaw increasing) lowers the left side.
	for id in ["spider_spiderling", "bee_fighter"]:
		var n := Registry.build(id, Color.RED)
		var skel := n.find_child("Skeleton", true, false) as Skeleton3D
		var body := skel.find_bone("Body")
		n.set("auto_speed", true)
		for k in 30:
			# Our own motion between frames: forward along -Z while turning left.
			n.set("_ground_delta", Transform3D(Basis(Vector3.UP, -0.03), Vector3(0, 0, 0.02)))
			n.call("_pose", 1.0 / 30.0)
		var right_up: float = (skel.get_bone_pose(body).basis * Vector3.RIGHT).y
		_check(right_up > 0.005, "%s does not bank into a left turn (right side y %.3f)" % [id, right_up])
		n.free()


## Tier visuals: tier 1 plain, tier 2 team armour plates, tier 3 ornate gold
## trim. Mutations must look upgraded from the unit they come from.
func _test_tiers_and_mutations_visible() -> void:
	var expect := {"ant_worker": 1, "spider_spiderling": 1, "ant_soldier": 2, "ant_spitter": 2, "spider_trapdoor": 2,
		"spider_widow": 2, "ant_major": 3, "spider_giant_tarantula": 3, "hero_queen_ant": 3, "hero_matriarch_spider": 3}
	for id: String in expect:
		var roles := _roles(id)
		var tier: int = expect[id]
		_check(roles.has("armor") == (tier >= 2), "%s tier %d armour plates: %s" % [id, tier, roles])
		_check(roles.has("trim") == (tier >= 3), "%s tier %d gold trim: %s" % [id, tier, roles])
	# Mutation pairs (from -> to): the result carries more geometry (plates,
	# sacs, bigger jaws) than its source.
	for pair in [["ant_worker", "ant_soldier"], ["ant_soldier", "ant_major"], ["ant_worker", "ant_spitter"],
			["ant_worker", "red_fire_spitter"], ["ant_worker", "yellow_runner"], ["spider_spiderling", "spider_trapdoor"],
			["spider_spiderling", "spider_widow"], ["spider_spiderling", "spider_weaver"],
			["spider_spiderling", "spider_giant_tarantula"]]:
		_check(_vertex_count(pair[1]) > _vertex_count(pair[0]), "%s does not look upgraded from %s" % [pair[1], pair[0]])


func _roles(id: String) -> PackedStringArray:
	var n := Registry.build(id, Color.RED)
	var mi := n.find_child("Mesh", true, false) as MeshInstance3D
	var out := PackedStringArray()
	for si in mi.mesh.get_surface_count():
		out.append(mi.mesh.surface_get_name(si))
	n.free()
	return out


func _vertex_count(id: String) -> int:
	var n := Registry.build(id, Color.RED)
	var mi := n.find_child("Mesh", true, false) as MeshInstance3D
	var v := 0
	for si in mi.mesh.get_surface_count():
		v += (mi.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	n.free()
	return v


func _test_library_returns_null_for_unknown() -> void:
	_check(Library.create("not_a_unit", Color.RED) == null, "library must return null for unknown ids")
	var n := Library.create("ant_worker", Color.RED)
	_check(n != null, "library must build known ids")
	if n:
		n.free()


static func _aabb(n: Node, xf: Transform3D) -> AABB:
	var box := AABB()
	var first := true
	for c in n.get_children():
		if not (c is Node3D):
			continue
		var cx: Transform3D = xf * (c as Node3D).transform
		if c is MeshInstance3D and (c as MeshInstance3D).mesh and c.name != "ShadowBlob":
			var b := cx * (c as MeshInstance3D).get_aabb()
			box = b if first else box.merge(b)
			first = false
		var sub := _aabb(c, cx)
		if sub.size != Vector3.ZERO:
			box = sub if first else box.merge(sub)
			first = false
	return box


static func _local_pos(root: Node3D, n: Node3D) -> Vector3:
	var xf := Transform3D.IDENTITY
	var cur: Node = n
	while cur != root and cur != null:
		xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf.origin


static func _json_files(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	var d := DirAccess.open(dir)
	if d == null:
		return out
	for f in d.get_files():
		if f.ends_with(".json"):
			out.append(dir.path_join(f))
	for sub in d.get_directories():
		out.append_array(_json_files(dir.path_join(sub)))
	return out
