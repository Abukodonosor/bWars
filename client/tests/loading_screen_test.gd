## Loader between Start and the match, headless, through the real click
## path (loading_screen.gd go_to, as MatchLauncher and the main menu call
## it): the loader is up on the click before the scene changes, the bar
## only moves forward through every step (data, map, units, terrain, props,
## HUD, models) over many frames (the window never hangs on one), it
## reaches 100%, the match then runs (sim ticks advance) and the loader
## fades out and is freed.
##   godot --headless --path client -s res://tests/loading_screen_test.gd
## Exits 0 on success, 1 on any failed check.
extends SceneTree

const LoadingScreen = preload("res://scripts/ui/loading_screen.gd")
const Game = preload("res://scripts/game.gd")

const MAP := "../maps/twin_hollows.json"
const STEPS := ["Loading data", "Loading map", "Placing units", "Building terrain", "Placing props",
	"Setting up the HUD", "Building models", "Ready"]

var failures: Array[String] = []
var checks := 0


func _init() -> void:
	_run.call_deferred()
	create_timer(240.0, true, false, true).timeout.connect(func() -> void:
		print("TIMEOUT: loading screen test did not finish")
		quit(1))


func check(cond: bool, msg: String) -> void:
	checks += 1
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond:
		failures.append(msg)


func _run() -> void:
	Game.force_demo = false
	Game.test_args = PackedStringArray(["--map=" + MAP, "--you=red_ants", "--ai=spiders", "--no-ai"])
	var before := current_scene
	LoadingScreen.go_to(self, "res://scenes/main.tscn")
	var ls := LoadingScreen.find(self)
	check(ls != null and ls.visible, "loader is up on the click itself")
	check(current_scene == before, "no scene change yet: the loader is drawn first")
	LoadingScreen.go_to(self, "res://scenes/main.tscn")
	check(root.get_children().filter(func(n) -> bool: return n.name.begins_with("LoadingScreen")).size() == 1,
		"a second click does not stack a second loader")
	await process_frame
	check(current_scene == before, "still the old scene one frame after the click")
	# Follow the bar frame by frame until the match is built.
	var seen: Array[String] = []
	var last := 0.0
	var backwards := false
	var frames := 0
	var game: Node = null
	var titles: Array[String] = []
	while frames < 3000:
		await process_frame
		frames += 1
		ls = root.get_node_or_null(LoadingScreen.NODE_NAME)
		if ls != null:
			var f: float = ls.fraction()
			backwards = backwards or f < last - 0.0001
			last = f
			if not seen.has(ls.step.text):
				seen.append(ls.step.text)
			if not titles.has(ls.title.text):
				titles.append(ls.title.text)
		if current_scene != null and current_scene != before and "game_build" in current_scene:
			game = current_scene
			if game.game_build.done:
				break
	check(game != null and game.game_build.done, "the match finished building (%d frames)" % frames)
	if game == null:
		_end()
		return
	print("  steps: %s" % [seen])
	for s: String in STEPS:
		check(seen.has(s), "step shown: %s" % s)
	check(not backwards, "the bar never moves back")
	check(last >= 0.999, "the bar reaches 100%% (%.0f%%)" % (last * 100.0))
	check(frames >= STEPS.size(), "built across frames, not in one (%d)" % frames)
	check(game.map != null and game.map.name.length() > 0, "the real map was loaded")
	check(game.map != null and titles.has(game.map.name), "the loader names the map (%s)" % [titles])
	check(game.process_mode != Node.PROCESS_MODE_DISABLED, "the match processes once built")
	var t0: int = game.world.tick
	for i in 30:
		await process_frame
	check(game.world.tick > t0, "the match runs (tick %d -> %d)" % [t0, game.world.tick])
	for i in 60:
		if root.get_node_or_null(LoadingScreen.NODE_NAME) == null:
			break
		await process_frame
	check(root.get_node_or_null(LoadingScreen.NODE_NAME) == null, "the loader faded out and is gone")
	_end()


func _end() -> void:
	print("\n%d checks, %d failed" % [checks, failures.size()])
	Game.test_args = PackedStringArray()
	if current_scene != null:
		current_scene.queue_free()
	await process_frame
	await process_frame
	quit(0 if failures.is_empty() else 1)
