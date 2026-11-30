## End screen layout, headless: victory and defeat at 1280x720 and
## 1920x1080 (end_screen.gd). The panel is centred and inside the screen,
## every text label is wider than 100 px (no one-letter-per-line column),
## the result and why lines read on one or two lines, every button is
## inside the screen, and the stats table lists every stat row.
##   godot --headless --path client -s res://tests/end_screen_layout_test.gd
extends SceneTree

const EndScreen = preload("res://scripts/ui/end_screen.gd")
const MatchStats = preload("res://scripts/match_stats.gd")
const H = preload("res://sim/tests/helpers.gd")

const SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1920, 1080)]

var failures: Array[String] = []
var checks := 0


func _init() -> void:
	_run.call_deferred()
	create_timer(60.0, true, false, true).timeout.connect(func() -> void:
		print("TIMEOUT")
		quit(1))


func check(cond: bool, msg: String) -> void:
	checks += 1
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond:
		failures.append(msg)


func _run() -> void:
	var w = H.make_world(1)
	var stats := MatchStats.new()
	stats.row(0)["killed"] = 42
	stats.row(1)["lost"] = 42
	for s in SIZES:
		root.size = s
		await process_frame
		for r: Array in [["victory", "all_buildings_destroyed", "Enemy lost all buildings."],
				["defeat", "baseless", "You had no main base for 5 minutes."]]:
			var es := EndScreen.new()
			root.add_child(es)
			es.show_end({"result": r[0], "reason": r[1], "time": 1148, "world": w, "stats": stats,
				"players": [0, 1] as Array[int], "names": {0: "You", 1: "Bot"}, "winners": [0] if r[0] == "victory" else [1],
				"local": 0, "announce": false})
			for i in 3:
				await process_frame
			_check(es, "%s at %s" % [r[0], s], r[2])
			es.free()
	print("\n%d checks, %d failed" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)


func _check(es, label: String, why: String) -> void:
	var vp := root.get_visible_rect()
	var frame: Rect2 = es._frame.get_global_rect()
	check(vp.encloses(frame), "%s: panel %s inside the screen %s" % [label, frame, vp.size])
	check(absf(frame.get_center().x - vp.get_center().x) < 2.0 and absf(frame.get_center().y - vp.get_center().y) < 2.0,
		"%s: panel centred" % label)
	check(frame.size.x <= 800.0, "%s: fixed width (%d)" % [label, frame.size.x])
	check_eq_text(es._why.text, why, "%s: why-line" % label)
	check(es._reason.get_global_rect().size.y < 64.0, "%s: result line not wrapped per letter (%s)" % [label, es._reason.size])
	var narrow: Array[String] = []
	var outside: Array[String] = []
	_walk(es._frame, narrow, outside, vp)
	check(narrow.is_empty(), "%s: every label wider than 100 px %s" % [label, narrow.slice(0, 4)])
	check(outside.is_empty(), "%s: every button inside the screen %s" % [label, outside])
	for n in ["KeepWatching", "PlayAgain", "MainMenu", "Quit"]:
		var b: Control = es.find_child(n, true, false)
		check(b != null and b.is_visible_in_tree(), "%s: %s button shown" % [label, n])
	check(es._table.get_child_count() == (MatchStats.COLUMNS.size() + 1) * 3, "%s: a row per stat" % label)


func _walk(n: Node, narrow: Array[String], outside: Array[String], vp: Rect2) -> void:
	if n is Control and not (n as Control).is_visible_in_tree():
		return
	if n is Label and not (n as Label).text.is_empty() and (n as Label).get_global_rect().size.x <= 100.0:
		narrow.append("%s '%s' %s" % [n.name, (n as Label).text, (n as Label).size])
	if n is Button and not vp.encloses((n as Button).get_global_rect()):
		outside.append("%s %s" % [n.name, (n as Button).get_global_rect()])
	for k in n.get_children():
		_walk(k, narrow, outside, vp)


func check_eq_text(a: String, b: String, msg: String) -> void:
	check(a == b, "%s ('%s')" % [msg, a])
