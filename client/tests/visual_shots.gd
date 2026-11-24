## Art check for lighting, shadows, models and animation in the real game
## scene (map match, real renderer). Saves PNGs to the dir after `--`.
##   godot --path client -s res://tests/visual_shots.gd -- /some/dir
##   BUGWARS_QUALITY=low godot ...   # check a quality preset
## Needs a display (not --headless).
extends SceneTree

const Driver = preload("scenario_driver.gd")
const Entity = preload("res://sim/entity.gd")
const EntityViewsRef = preload("res://scripts/entity_views.gd")

var d: Driver
var out_dir := "/tmp/bugwars_visual"


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		out_dir = args[0]
	_run.call_deferred()
	create_timer(240.0).timeout.connect(func() -> void:
		print("TIMEOUT")
		quit(1))


func _shot(name: String, hud := false) -> void:
	d.game.hud.visible = hud
	await d.screenshot(out_dir.path_join(name + ".png"))
	d.game.hud.visible = true


func _zoom(dist: float) -> void:
	var rig = d.game.camera_rig
	rig.distance = dist
	rig._target_distance = dist
	rig._place_camera()


func _run() -> void:
	d = Driver.new(self)
	var map_path := ProjectSettings.globalize_path("res://").path_join("../maps/twin_hollows.json").simplify_path()
	await d.start(PackedStringArray(["--map=" + map_path, "--you=ants", "--ai=spiders", "--sandbox", "--seed=3", "--no-ai"]))
	var g := d.game
	var w = g.world
	g.hud.message_label.visible = false
	# Let workers spread out to the resource fields so the base looks played.
	var workers := d.ids_of(0, "ant_worker")
	var food: Entity = d.first_of_kind(-1, Entity.Kind.RESOURCE, "food_node")
	if food != null:
		for c in g.Orders.gather(w, 0, workers, food):
			w.issue(c)
	for i in 200:
		g._step_sim()
	await d.frames(30)
	await _shot("base_default", true)
	_zoom(g.camera_rig.min_distance)
	await d.frames(10)
	await _shot("base_close")
	_zoom(g.camera_rig.max_distance)
	await d.frames(10)
	await _shot("base_far")

	# Enemy base (spider buildings) and building stages / damage.
	var nest: Entity = d.first_of_kind(1, Entity.Kind.BUILDING, "spider_nest")
	if nest != null:
		g.camera_rig.focus(EntityViewsRef.to_3d(nest.position) + Vector3(0, 0, 3))
		_zoom(26.0)
		await d.frames(10)
		await _shot("spider_base")
	var stages: Array = []
	var origin := EntityViewsRef.to_3d(d.first_of_kind(0, Entity.Kind.BUILDING, "ant_hive").position)
	var kinds := ["ant_chitin_forge", "ant_venom_nest", "ant_evolution_tower", "ant_fungus_garden"]
	for i in kinds.size():
		var p := Vector2(origin.x - 9 + i * 6, origin.z + 26)
		stages.append(w.spawn_building(kinds[i], 0, Vector2i(int(p.x * 1000), int(p.y * 1000))))
	# Scaffold, growing, damaged, wrecked.
	stages[0].constructing = true
	stages[0].build_total = 100
	stages[0].build_progress = 10
	stages[1].constructing = true
	stages[1].build_total = 100
	stages[1].build_progress = 65
	stages[2].hp = int(stages[2].hp * 0.5)
	stages[3].hp = int(stages[3].hp * 0.15)
	g.camera_rig.focus(Vector3(origin.x, 0, origin.z + 27))
	_zoom(22.0)
	await d.frames(40)
	await _shot("building_stages")

	# A melee brawl on open ground: walking, turning, attacking, dying.
	var hive: Entity = d.first_of_kind(0, Entity.Kind.BUILDING, "ant_hive")
	var c := Vector2(hive.position) / 1000.0 + Vector2(0, 14)
	var army: Array[int] = []
	for i in 8:
		var id: String = ["ant_soldier", "ant_worker", "ant_spitter", "ant_major"][i % 4]
		army.append(w.spawn_unit(id, 0, Vector2i(int((c.x - 4 + i) * 1000), int((c.y + 3) * 1000))).id)
	var foes: Array[int] = []
	for i in 6:
		var id: String = ["spider_trapdoor", "spider_spiderling", "spider_widow"][i % 3]
		foes.append(w.spawn_unit(id, 1, Vector2i(int((c.x - 3 + i * 1.3) * 1000), int((c.y - 4) * 1000))).id)
	for b in ["bee_worker", "bee_fighter"]:
		if w.data.units.has(b):
			w.spawn_unit(b, 0, Vector2i(int((c.x + 5) * 1000), int((c.y) * 1000)))
	g.camera_rig.focus(Vector3(c.x, 0, c.y + 2))
	_zoom(g.camera_rig.min_distance)
	await d.frames(5)
	await _shot("battle_start")
	for cmd in g.Orders.attack_move(w, 0, army, Vector2i(int(c.x * 1000), int((c.y - 6) * 1000))):
		w.issue(cmd)
	for cmd in g.Orders.attack_move(w, 1, foes, Vector2i(int(c.x * 1000), int((c.y + 6) * 1000))):
		w.issue(cmd)
	# Real-time stepping so the client animation (turning, gait) runs.
	for t in [45, 30, 60]:
		await d.frames(t)
		await _shot("battle_%d" % t)
	print("done")
	quit(0)
