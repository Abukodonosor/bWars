## Map-mode end-to-end check: the main scene started with the editor's launch
## flags on a real map file.
##   godot --headless --path client -s res://tests/map_match_test.gd
## Exits 0 on success, 1 on any failed check.
extends SceneTree

const Driver = preload("scenario_driver.gd")
const Entity = preload("res://sim/entity.gd")
const TestRunner = preload("res://sim/tests/test_runner.gd")

const MAP := "../maps/twin_hollows.json"

var d: Driver
var failures: Array[String] = []
var checks := 0
var _errors: TestRunner.ErrorCounter


func _init() -> void:
	_errors = TestRunner.ErrorCounter.new()
	OS.add_logger(_errors)
	_run.call_deferred()
	create_timer(120.0).timeout.connect(func() -> void:
		print("TIMEOUT: map match did not finish")
		quit(1))


func check(cond: bool, msg: String) -> void:
	checks += 1
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond:
		failures.append(msg)


func _run() -> void:
	var map_path := ProjectSettings.globalize_path("res://").path_join(MAP).simplify_path()
	d = Driver.new(self)
	await d.start(PackedStringArray(["--map=" + map_path, "--you=ants", "--ai=spiders", "--sandbox", "--seed=3",
		"--focus=24,24"]))
	var g := d.game
	var w = g.world
	check(g.map != null and g.map.id == "twin_hollows", "map loaded from the --map flag")
	check(w.rng.get_state() != 0 and g.opts["seed"] == 3, "--seed parsed")
	check(d.ids_of(0, "ant_hive").size() == 1 and d.ids_of(1, "spider_nest").size() == 1,
		"--you / --ai pick each side's faction start")
	check(not d.ids_of(0, "ant_chitin_forge").is_empty(), "--sandbox adds mutation buildings")
	check(w.map_bounds.size.x == 128000, "sim placement bounds come from the map size")
	check(g.terrain != null and not g.get_node("Ground").visible, "terrain replaces the flat ground")
	var entrances: Array = w.entities().filter(func(e: Entity) -> bool: return e.type_id == "neutral_burrow_entrance")
	check(entrances.size() == 2 and entrances[0].linked_to == entrances[1].id and entrances[1].linked_to == entrances[0].id,
		"map tunnel pair (tunnel_id / linked_to) is linked in the sim")
	check(g.hud.minimap.terrain != null, "minimap shows the map's terrain")
	var water := Vector2i(-1, -1)
	for y in g.map.height:
		for x in g.map.width:
			var c := Vector2((x + 0.5) * g.map.cell_size, (y + 0.5) * g.map.cell_size)
			if water.x < 0 and not g.map.is_passable(c, "ground"):
				water = Vector2i(int(c.x * 1000), int(c.y * 1000))
	check(water.x >= 0 and not w.ground_passable(water), "the sim knows where water is (from the map)")
	var creeps: Array = w.entities().filter(func(e: Entity) -> bool: return e.owner == -1 and e.is_unit())
	check(not creeps.is_empty(), "neutral creeps from the map are spawned (%d)" % creeps.size())

	# Picking on terrain: clicking a worker selects it even on uneven ground.
	var worker := d.ids_of(0, "ant_worker")[0]
	await d.frames(3)
	await d.click(d.screen_of(worker))
	check(g.selection.ids.size() == 1 and g.selection.ids[0] == worker, "click selects a unit on terrain")
	var e: Entity = w.get_entity(worker)
	var y: float = g.views.interpolated_position(worker).y
	check(absf(y - g.map.height_at(Vector2(e.position.x / 1000.0, e.position.y / 1000.0))) < 0.01,
		"units stand on the terrain height")

	# The AI acts through Commands.
	var ai_busy := false
	for i in 400:
		g._step_sim()
		if w.entities().any(func(x: Entity) -> bool: return x.owner == 1 and x.is_unit() and x.order != Entity.Order.IDLE):
			ai_busy = true
			break
	check(ai_busy, "the AI gives its units orders")

	check(_errors.count == 0, "no script errors (%s)" % _errors.last)
	print("\n%d checks, %d failed" % [checks, failures.size()])
	await d.shutdown(_errors)
	quit(0 if failures.is_empty() else 1)
