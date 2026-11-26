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


## Open ground for unit `i`: a clear 16 x 16 square found by sweeping a grid.
func _open_spot(w, i: int) -> Vector2i:
	var found := 0
	for gx in range(-6, 7):
		for gz in range(-6, 7):
			var c := Vector2i(gx * 9000, gz * 9000)
			var clear := true
			for o in [Vector2i(0, 0), Vector2i(8000, 0), Vector2i(-8000, 0), Vector2i(0, 8000), Vector2i(0, -8000)]:
				if w.placement_error("ant_house", c + o) != "":
					clear = false
					break
			if clear:
				if found == i:
					return c
				found += 1
	return Vector2i(i * 9000, 0)


func _run() -> void:
	var d := Driver.new(self)
	# The flat demo world, so paths are straight lines we can measure.
	await d.start()
	var g := d.game
	var w = g.world
	g.ai = null
	# The four axes plus the case from the user's screenshot: sim (+X, -Y),
	# where reading facing as radians put the head ~110 degrees off.
	var dirs := {"+X": Vector2i(1, 0), "-X": Vector2i(-1, 0), "+Z": Vector2i(0, 1), "-Z": Vector2i(0, -1),
		"+X-Y": Vector2i(1, -1), "-X+Y": Vector2i(-1, 1)}
	for ui in UNITS.size():
		var type_id: String = UNITS[ui]
		var owner := 1 if type_id.begins_with("spider") else 0
		# An open spot (the sim's own placement check for a house-sized
		# footprint), away from the others, so nothing bends the path.
		var lane := _open_spot(w, ui)
		var u: Entity = w.spawn_unit(type_id, owner, lane)
		g.camera_rig.focus(Vector3(lane.x / 1000.0, 0, lane.y / 1000.0))
		for name: String in dirs:
			var dir: Vector2i = dirs[name]
			# Each leg lasts ~2.5 s at this unit's speed (fast runners too).
			var leg := float(u.speed) * 20.0 * 2.5
			var goal := u.position + Vector2i(Vector2(dir).normalized() * leg)
			for c in g.Orders.move(w, owner, [u.id] as Array[int], goal):
				w.issue(c)
			# Real time: sim ticks plus the client's interpolation and turning.
			var worst := 999.0
			var head_ok := false
			var sum_fwd := Vector2.ZERO
			var sum_vel := Vector2.ZERO
			# Headless frames are uncapped: wait real time for the sim ticks
			# and the client's eased turn, then sample for a while.
			await create_timer(0.9).timeout
			for f in 30:
				await create_timer(0.03).timeout
				if u.velocity == Vector2i.ZERO:
					continue
				var root: Node3D = g.views.model_of(u.id).get_parent()
				var fwd := -root.global_basis.z
				var vel := Vector3(u.velocity.x, 0, u.velocity.y).normalized()
				# Averaged over the window: steering jitter (avoidance) swings the
				# velocity tick to tick; the eased turn deliberately smooths it.
				sum_fwd += Vector2(fwd.x, fwd.z).normalized()
				sum_vel += Vector2(vel.x, vel.z)
				var rig: Node = g.views.call("animated_model", g.views.model_of(u.id))
				var skel := rig.find_child("Skeleton", true, false) as Skeleton3D
				var head_w := skel.global_transform * skel.get_bone_global_pose(skel.find_bone("Head")).origin
				var body_w := skel.global_transform * skel.get_bone_global_pose(skel.find_bone("Body")).origin
				if (head_w - body_w).dot(vel) > 0.0:
					head_ok = true
			if sum_vel != Vector2.ZERO:
				worst = absf(rad_to_deg(sum_fwd.angle_to(sum_vel)))
			_check(worst <= MAX_DEG, "%s moving %s faces %.0f degrees off its velocity" % [type_id, name, worst])
			_check(head_ok, "%s moving %s: the head does not lead" % [type_id, name])
			# No teleport back (it would leave the sim's old path behind): the
			# next direction starts where this move stopped.
	print("orientation test: %s" % ("ok" if _fails == 0 else "%d failed" % _fails))
	quit(0 if _fails == 0 else 1)
