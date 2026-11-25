## Units face where they walk, end to end on the real match scene (headless):
## each unit is moved along +X, -X, +Z and -Z by real sim steps; once the
## turn completes, its node's -Z axis must align with the sim velocity
## within a few degrees (no 90 or 180 degree offset), and its head bone must
## lead the body in world space.
##   godot --headless --path client -s res://tests/orientation_test.gd
extends SceneTree

const Driver = preload("scenario_driver.gd")
const Entity = preload("res://sim/entity.gd")
const MAX_DEG := 12.0
const UNITS := ["ant_worker", "ant_soldier", "yellow_runner", "spider_trapdoor", "spider_giant_tarantula"]
## Run with --you=yellow_ants too: the screenshot was a yellow worker.

var _fails := 0


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_fails += 1
		print("  FAIL  ", msg)


func _init() -> void:
	_run.call_deferred()
	create_timer(300.0).timeout.connect(func() -> void:
		print("TIMEOUT")
		quit(1))


func _run() -> void:
	var d := Driver.new(self)
	var map_path := ProjectSettings.globalize_path("res://").path_join("../maps/twin_hollows.json").simplify_path()
	await d.start(PackedStringArray(["--map=" + map_path, "--you=ants", "--ai=spiders", "--seed=3", "--no-ai"]))
	var g := d.game
	var w = g.world
	var hive: Entity = d.first_of_kind(0, Entity.Kind.BUILDING, "ant_hive")
	var base := Vector2i(hive.position.x, hive.position.y + 14000)
	# The four axes plus the case from the user's screenshot: sim (+X, -Y),
	# where reading facing as radians put the head ~110 degrees off.
	var dirs := {"+X": Vector2i(1, 0), "-X": Vector2i(-1, 0), "+Z": Vector2i(0, 1), "-Z": Vector2i(0, -1),
		"+X-Y": Vector2i(1, -1), "-X+Y": Vector2i(-1, 1)}
	for type_id: String in UNITS:
		var owner := 1 if type_id.begins_with("spider") else 0
		var u: Entity = w.spawn_unit(type_id, owner, base)
		g.camera_rig.focus(Vector3(base.x / 1000.0, 0, base.y / 1000.0))
		for name: String in dirs:
			var dir: Vector2i = dirs[name]
			var goal := u.position + Vector2i(Vector2(dir).normalized() * 9000.0)
			for c in g.Orders.move(w, owner, [u.id] as Array[int], goal):
				w.issue(c)
			# Real time: sim ticks plus the client's interpolation and turning.
			var worst := 999.0
			var head_ok := false
			# Headless frames are uncapped: wait real time for the sim ticks
			# and the client's eased turn, then sample for a while.
			await create_timer(1.2).timeout
			for f in 15:
				await create_timer(0.05).timeout
				if u.velocity == Vector2i.ZERO:
					continue
				var root: Node3D = g.views.model_of(u.id).get_parent()
				var fwd := -root.global_basis.z
				var vel := Vector3(u.velocity.x, 0, u.velocity.y).normalized()
				var ang := rad_to_deg(Vector2(fwd.x, fwd.z).normalized().angle_to(Vector2(vel.x, vel.z)))
				worst = minf(worst, absf(ang))
				var rig: Node = g.views.call("animated_model", g.views.model_of(u.id))
				var skel := rig.find_child("Skeleton", true, false) as Skeleton3D
				var head_w := skel.global_transform * skel.get_bone_global_pose(skel.find_bone("Head")).origin
				var body_w := skel.global_transform * skel.get_bone_global_pose(skel.find_bone("Body")).origin
				if (head_w - body_w).dot(vel) > 0.0:
					head_ok = true
			_check(worst <= MAX_DEG, "%s moving %s faces %.0f degrees off its velocity" % [type_id, name, worst])
			_check(head_ok, "%s moving %s: the head does not lead" % [type_id, name])
			u.position = base   # next direction from the same spot
	print("orientation test: %s" % ("ok" if _fails == 0 else "%d failed" % _fails))
	quit(0 if _fails == 0 else 1)
