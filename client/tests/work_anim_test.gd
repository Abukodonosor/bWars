## Worker animations end to end on the real match scene, headless: sim
## state drives the gestures (gathering, building), cargo shows while
## carrying, drop-offs float a "+N", a busy building pulses.
##   godot --headless --path client -s res://tests/work_anim_test.gd
extends SceneTree

const Driver = preload("scenario_driver.gd")
const Entity = preload("res://sim/entity.gd")

var _fails := 0


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_fails += 1
		print("  FAIL  ", msg)


func _init() -> void:
	_run.call_deferred()
	create_timer(240.0).timeout.connect(func() -> void:
		print("TIMEOUT")
		quit(1))


func _run() -> void:
	var d := Driver.new(self)
	var map_path := ProjectSettings.globalize_path("res://").path_join("../maps/twin_hollows.json").simplify_path()
	await d.start(PackedStringArray(["--map=" + map_path, "--you=red_ants", "--ai=spiders", "--seed=3", "--no-ai"]))
	var g := d.game
	var w = g.world
	w.add_resources(0, {"food": 2000, "minerals": 2000})
	var workers := d.ids_of(0, "ant_worker")
	_check(workers.size() >= 4, "workers at start")
	var minerals: Entity = null
	for e in w.entities():
		if e.kind == Entity.Kind.RESOURCE and e.resource_kind == "minerals":
			minerals = e
			break
	var gatherers: Array[int] = [workers[0], workers[1]]
	for c in g.Orders.gather(w, 0, gatherers, minerals):
		w.issue(c)
	# Run until a gatherer harvests, then until one carries.
	var saw_gather := false
	var saw_cargo := false
	var saw_label := false
	for i in 900:
		await d.frames(1)
		var rig: Node = g.views.call("animated_model", g.views.model_of(workers[0]))
		if rig != null and str(rig.call("work_kind")).begins_with("gather_minerals"):
			saw_gather = true
		if rig != null and bool((rig.call("cargo") as Dictionary).visible):
			saw_cargo = true
		for n in g.combat_fx.get_children():
			if n is Label3D and (n as Label3D).text.begins_with("+"):
				saw_label = true
		if saw_gather and saw_cargo and saw_label:
			break
	_check(saw_gather, "a harvesting worker plays gather_minerals")
	_check(saw_cargo, "a returning worker shows its cargo")
	_check(saw_label, "a drop-off floats '+N'")
	# Build: a crew on a new site works and raises dust.
	var hive: Entity = d.first_of_kind(0, Entity.Kind.BUILDING, "ant_hive")
	# First legal spot on a ring around the hive (the sim's own check).
	var site := Vector2i.ZERO
	for k in 48:
		var ang := k * TAU / 16.0
		var dist := 8000 + (k / 16) * 3000
		var cand := Vector2i(hive.position.x + int(cos(ang) * dist), hive.position.y + int(sin(ang) * dist))
		if w.placement_error("ant_house", cand) == "":
			site = cand
			break
	_check(site != Vector2i.ZERO, "found a legal build site")
	var crew: Array[int] = [workers[2], workers[3]]
	for c in g.Orders.build(w, 0, crew, "ant_house", site):
		w.issue(c)
	var saw_build := false
	var rejected := ""
	for i in 900:
		await d.frames(1)
		for ev in w.events:
			if ev["type"] == "rejected":
				rejected = str(ev)
		for id in crew:
			var rig: Node = g.views.call("animated_model", g.views.model_of(id))
			if rig != null and rig.call("work_kind") == "build":
				saw_build = true
		if saw_build:
			break
	if rejected != "":
		print("  note: ", rejected)
	_check(saw_build, "a worker in a build slot plays the build animation")
	# A training hive pulses.
	for c in g.Orders.train(w, 0, [hive.id] as Array[int], "ant_worker"):
		w.issue(c)
	await d.frames(10)
	var hive_model: Node = g.views.model_of(hive.id)
	_check(hive_model != null and bool(hive_model.call("is_working")), "a training hive is working")
	print("work anim test: %s" % ("ok" if _fails == 0 else "%d failed" % _fails))
	await d.shutdown()
	quit(0 if _fails == 0 else 1)
