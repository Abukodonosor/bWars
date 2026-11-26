## Unit LOD end to end on the real match scene, headless: a big army, the
## animated budget, far units batched as statues, rings batched, overlay
## stats fed. Frame rates are NOT measured here (headless renders nothing);
## check real FPS with the in-game F10 overlay.
##   godot --headless --path client -s res://tests/render_lod_test.gd
extends SceneTree

const Driver = preload("scenario_driver.gd")
const Entity = preload("res://sim/entity.gd")
const Settings = preload("res://scripts/render_settings.gd")
const PerfStats = preload("res://scripts/perf_stats.gd")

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
	await d.start(PackedStringArray(["--map=" + map_path, "--you=ants", "--ai=spiders", "--sandbox", "--seed=3", "--no-ai"]))
	var g := d.game
	var w = g.world
	var gfx: Node = g.get_node("Graphics")
	gfx.call("set_quality", "low", false)
	var p: Dictionary = Settings.current
	_check(Settings.current_level == "low", "Graphics node applied low")
	var hive: Entity = d.first_of_kind(0, Entity.Kind.BUILDING, "ant_hive")
	var c := Vector2(hive.position) / 1000.0 + Vector2(0, 12)
	var ids: Array[int] = []
	for i in 200:
		ids.append(w.spawn_unit(["ant_worker", "ant_soldier"][i % 2], 0,
				Vector2i(int((c.x - 10 + i % 20) * 1000), int((c.y + i / 20) * 1000))).id)
	g.camera_rig.focus(Vector3(c.x, 0, c.y + 4))
	g.camera_rig.distance = g.camera_rig.max_distance
	g.camera_rig._target_distance = g.camera_rig.max_distance
	g.selection.box(d.entities(ids.slice(0, 30)), false)
	await d.frames(20)
	print("lod: units %d animated %d statues %d (budget %d)" % [PerfStats.units, PerfStats.animated, PerfStats.statues,
		int(p.max_animated)])
	_check(PerfStats.animated <= int(p.max_animated), "animated units within the low budget")
	_check(PerfStats.statues > 0, "far units drawn as statues")
	var statue_batches: Array = g.views.find_children("*", "MultiMeshInstance3D", false, false).filter(
			func(n: Node) -> bool: return str(n.name).contains("Statues") or n.get_meta("statues", false))
	var instanced := 0
	for mmi in statue_batches:
		instanced += (mmi as MultiMeshInstance3D).multimesh.visible_instance_count
	_check(instanced == PerfStats.statues, "every statue drawn by a MultiMesh (%d vs %d)" % [instanced, PerfStats.statues])
	_check(statue_batches.size() <= 4, "one batch per type and team, not per unit (%d)" % statue_batches.size())
	var rings: Array = g.views.find_children("*", "MultiMeshInstance3D", false, false).filter(
			func(n: Node) -> bool: return n.get_meta("rings", false))
	var ring_count := 0
	for mmi in rings:
		ring_count += (mmi as MultiMeshInstance3D).multimesh.visible_instance_count
	_check(rings.size() == 1 and ring_count == 30, "30 selection rings in one batch (%d in %d)" % [ring_count, rings.size()])
	_check(g.views.find_children("Ring", "MeshInstance3D", true, false).is_empty(), "no per-unit ring meshes")
	_check(PerfStats.units >= 200, "overlay sees the units")
	var discs := 0
	var disc_batches: Array = g.views.find_children("*", "MultiMeshInstance3D", false, false).filter(
			func(n: Node) -> bool: return n.get_meta("discs", false))
	for mmi in disc_batches:
		discs += (mmi as MultiMeshInstance3D).multimesh.visible_instance_count
	_check(discs >= 200 and disc_batches.size() <= 3, "a contact disc under every ground unit, batched per team (%d in %d)" % [discs, disc_batches.size()])
	# Default zoom (34 m) on low: the nearer units animate. Fully zoomed out
	# they may all be statues; that is the low preset's point.
	g.camera_rig.distance = 34.0
	g.camera_rig._target_distance = 34.0
	await d.frames(12)
	_check(PerfStats.animated > 0 and PerfStats.animated <= int(p.max_animated),
			"default zoom on low: some units animate, within budget (%d)" % PerfStats.animated)
	# Zoom in on a few: they come back to full animation.
	g.camera_rig.distance = g.camera_rig.min_distance
	g.camera_rig._target_distance = g.camera_rig.min_distance
	await d.frames(12)
	_check(PerfStats.animated > 0, "zoomed in, near units animate again")
	gfx.call("set_quality", "ultra", false)
	await d.frames(8)
	_check(PerfStats.animated > 0 and Settings.current_level == "ultra", "ultra applied at runtime")
	# Evolution in place (Agent K's hero forms change type_id): the model is
	# swapped and the old form crumbles away.
	var unit = w.get_entity(ids[0])
	var before: Node3D = g.views.model_of(unit.id)
	unit.type_id = "ant_soldier"
	await d.frames(3)
	var after: Node3D = g.views.model_of(unit.id)
	_check(after != before and after.name.contains("AntSoldier"), "type change rebuilds the model (%s)" % after.name)
	_check(is_instance_valid(before) and before.name == "Evolving", "the old form plays its transformation")
	await d.frames(70)
	_check(not is_instance_valid(before), "the old form is freed after fading")
	print("render lod test: %s" % ("ok" if _fails == 0 else "%d failed" % _fails))
	await d.shutdown()
	quit(0 if _fails == 0 else 1)
