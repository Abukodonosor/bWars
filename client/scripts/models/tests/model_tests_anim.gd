## Model smoke tests, part 2: attack animations and poses, lunge timing,
## worker animations, orientation conventions, tier and mutation visuals.
## Run from run_model_tests.gd.
extends "model_tests_build.gd"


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
