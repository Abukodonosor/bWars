## Visual check: plays a scripted sequence in the real renderer and saves
## screenshots to /tmp/bugwars/*.png (or the dir given after `--`).
##   godot --path client -s res://tests/screenshot_tour.gd [-- /some/dir]
## Needs a display (not --headless): headless renders nothing to capture.
extends SceneTree

const Driver = preload("scenario_driver.gd")
const Entity = preload("res://sim/entity.gd")

var d: Driver
var out_dir := "/tmp/bugwars"


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		out_dir = args[0]
	_run.call_deferred()
	create_timer(180.0).timeout.connect(func() -> void:
		print("TIMEOUT")
		quit(1))


func _shot(name: String) -> void:
	await d.screenshot(out_dir.path_join(name + ".png"))


func _run() -> void:
	d = Driver.new(self)
	await d.start()
	var g := d.game
	var w = g.world
	g.hud.message_label.visible = false
	await d.frames(10)
	await _shot("01_start")

	# Workers gather a little first so the economy numbers move.
	var workers := d.ids_of(0, "ant_worker")
	var food: Entity = d.first_of_kind(-1, Entity.Kind.RESOURCE, "food_node")
	var gatherers: Array[int] = [workers[3], workers[4]]
	for c in g.Orders.gather(w, 0, gatherers, food):
		w.issue(c)
	await d.sim_ticks(200)

	# Box select in progress, then the result with shift-queued waypoints.
	var rect := Rect2(d.screen_of(workers[0]), Vector2.ZERO)
	for id in workers.slice(0, 3):
		rect = rect.expand(d.screen_of(id))
	rect = rect.grow(28)
	d._motion(rect.position)
	d._button(rect.position, MOUSE_BUTTON_LEFT, true, false, false, false)
	await d.frames(1)
	for i in range(1, 5):
		d._motion(rect.position.lerp(rect.end, i / 4.0))
		await d.frames(1)
	await _shot("02_box_select")
	d._button(rect.end, MOUSE_BUTTON_LEFT, false, false, false, false)
	await d.frames(2)
	var base := Vector3(g.BASES[0].x, 0, g.BASES[0].y)
	await d.click(d.screen_of_ground(base + Vector3(-6, 0, 10)), MOUSE_BUTTON_RIGHT)
	await d.click(d.screen_of_ground(base + Vector3(2, 0, 13)), MOUSE_BUTTON_RIGHT, true)
	await d.click(d.screen_of_ground(base + Vector3(9, 0, 9)), MOUSE_BUTTON_RIGHT, true)
	await d.sim_ticks(4)
	await _shot("03_selection_and_queued_paths")

	# Build menu and placement ghost, valid then invalid.
	await d.click(d.screen_of(workers[0]))
	await d.key(KEY_B)
	await _shot("04_build_menu")
	await d.click(d.card_slot("build", "ant_feeder"))
	var site := base + Vector3(-14, 0, -2)
	d._motion(d.screen_of_ground(site))
	await d.frames(4)
	await _shot("05_ghost_valid")
	var hive: Entity = d.first_of_kind(0, Entity.Kind.BUILDING, "ant_hive")
	d._motion(d.screen_of(hive.id))
	await d.frames(4)
	await _shot("06_ghost_invalid")
	await d.click(d.screen_of_ground(site))
	await d.sim_ticks(200)
	var feeder: Entity = d.first_of_kind(0, Entity.Kind.BUILDING, "ant_feeder")
	if feeder != null:
		await d.click(d.screen_of(feeder.id))
	await d.sim_ticks(150)
	await _shot("07_construction")

	# Mutation: worker into the forge, forge selected showing progress.
	var forge: Entity = d.first_of_kind(0, Entity.Kind.BUILDING, "ant_chitin_forge")
	await d.click(d.screen_of(workers[1]))
	await d.click(d.card_slot("mutate_page"))
	await _shot("08_mutate_menu")
	await d.click(d.card_slot("mutate", "mut_ant_worker_to_soldier"))
	for i in 400:
		g._step_sim()
		if w.mutations_in(forge.id).size() > 0:
			break
	await d.sim_ticks(120)
	await d.click(d.screen_of(forge.id))
	await _shot("09_mutation_progress")

	# Hive training queue and a single unit's portrait.
	await d.click(d.screen_of(hive.id))
	for i in 3:
		await d.click(d.card_slot("train", "ant_worker"))
	await d.sim_ticks(60)
	await _shot("10_hive_training")
	for i in 400:
		g._step_sim()
		if d.ids_of(0, "ant_soldier").size() > 0:
			break
	await d.sim_ticks(10)
	var soldier := d.ids_of(0, "ant_soldier")
	if not soldier.is_empty():
		await d.click(d.screen_of(soldier[0]))
		await _shot("11_unit_portrait")
	# Mixed selection with Tab subgroups.
	await d.drag(d.screen_of_ground(base + Vector3(-16, 0, -6)), d.screen_of_ground(base + Vector3(16, 0, 16)))
	await d.key(KEY_TAB)
	await _shot("12_mixed_selection_tab")
	print("done")
	quit(0)
