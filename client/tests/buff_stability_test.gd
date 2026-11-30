## The centre panel stays static while buffs and debuffs come and go,
## headless, at 1280x720 and 1920x1080: for a worker, a hero and a group,
## 0, 1, 6 and 9 effects (past 6 the last slot reads "+N") leave every rect in the
## selection panel and the spell strip exactly where they were, and over
## 120 frames with effects applying and expiring no node is added to or
## freed from the panel (buff_strip.gd icons are made once).
##   godot --headless --path client -s res://tests/buff_stability_test.gd
extends SceneTree

const Driver = preload("scenario_driver.gd")
const Fixed = preload("res://sim/fixed.gd")
const AbilityState = preload("res://sim/ability_state.gd")
const GameData = preload("res://sim/game_data.gd")

const SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1920, 1080)]

var d: Driver
var failures: Array[String] = []
var checks := 0
var _churn := 0
var _panel: Node


func _init() -> void:
	_run.call_deferred()
	create_timer(240.0, true, false, true).timeout.connect(func() -> void:
		print("TIMEOUT")
		quit(1))


func check(cond: bool, msg: String) -> void:
	checks += 1
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond:
		failures.append(msg)


func _run() -> void:
	d = Driver.new(self)
	await d.start()
	Engine.time_scale = 0.0
	var g := d.game
	var w = g.world
	var b: Vector2 = g.BASES[0]
	var at := func(i: int) -> Vector2i: return Vector2i(Fixed.from_float(b.x + i * 2), Fixed.from_float(b.y + 8))
	var worker = w.spawn_unit("ant_worker", 0, at.call(0))
	var soldier = w.spawn_unit("ant_soldier", 0, at.call(1))
	var spitter = w.spawn_unit("ant_spitter", 0, at.call(2))
	var hero = w.spawn_unit("hero_queen_ant", 0, at.call(3))
	_panel = g.hud.selection_panel
	node_added.connect(func(n: Node) -> void: _count(n))
	node_removed.connect(func(n: Node) -> void: _count(n))
	for s in SIZES:
		root.size = s
		await d.frames(4)
		for c: Array in [["worker", [worker], worker], ["hero", [hero], hero], ["group", [worker, soldier, spitter], worker]]:
			await _case("%s at %s" % [c[0], s], c[1], c[2])
	print("\n%d checks, %d failed" % [checks, failures.size()])
	await d.shutdown()
	quit(0 if failures.is_empty() else 1)


func _count(n: Node) -> void:
	if _panel != null and is_instance_valid(_panel) and _panel.is_ancestor_of(n):
		_churn += 1


func _case(label: String, units: Array, target) -> void:
	var g := d.game
	var ids: Array[int] = []
	for u in units:
		_clear(u)
		ids.append(u.id)
	g.selection._replace_ids(ids)
	await d.frames(6)
	# The block shows the focused unit (a group's Tab subgroup first).
	target = g.world.get_entity(_panel.focused_id())
	var base := _rects()
	_churn = 0
	for n in [0, 1, 6, 9]:
		_clear(target)
		for i in n:
			_buff(target, i, 600)
		await d.frames(3)
		var diff := _diff(base, _rects())
		check(diff.is_empty(), "%s, %d effects: nothing moved %s" % [label, n, diff.slice(0, 3)])
		var strip = _panel._details._extras
		var want: int = n if n <= strip.SLOTS else strip.SLOTS - 1
		check(strip.shown() == want and strip._more.visible == (n > strip.SLOTS),
			"%s, %d effects: %d icons%s" % [label, n, strip.shown(), " and +%d" % (n - want) if n > want else ""])
	# 120 frames: effects with short timers expire while new ones land.
	_clear(target)
	var moved: Array[String] = []
	for f in 120:
		if f % 20 == 0:
			for i in (f / 20) % 4 + 1:
				_buff(target, f + i, 8 + i * 6)
		await d.sim_ticks(1)
		if moved.is_empty():
			moved = _diff(base, _rects())
	check(moved.is_empty(), "%s: 120 frames of effects, no rect changed %s" % [label, moved.slice(0, 3)])
	check(_churn == 0, "%s: no node added or freed in the panel (%d)" % [label, _churn])
	_clear(target)


func _buff(e, i: int, ticks: int) -> void:
	var st: Array = [["stat_mod", "damage", 20], ["stat_mod", "speed", -25], ["dot", "", 0], ["stat_mod", "armor", 0],
		["stun", "", 0], ["stat_mod", "attack_speed", 15]][i % 6]
	var b := AbilityState.Buff.new()
	b.key = "test#%d" % i
	b.ability_id = d.game.world.data.abilities.keys()[i % 7]
	b.type = st[0]
	b.stat = st[1]
	b.mul_delta = st[2]
	b.add_milli = 1000 if st[1] == "armor" else 0
	b.dot_milli = 1 if st[0] == "dot" else 0
	b.ticks_left = ticks
	d.game.world.abilities._add_buff(e, b, GameData.EffectDef.new())


func _clear(e) -> void:
	if e.ability_state != null:
		e.ability_state.buffs.clear()


## Every Control in the panel and the spell strip -> its global rect.
func _rects() -> Dictionary:
	var out := {}
	_walk(_panel, out)
	out["ability_bar"] = d.game.hud.ability_bar.get_global_rect()
	out["panel"] = (_panel as Control).get_global_rect()
	return out


func _walk(n: Node, out: Dictionary) -> void:
	if n is Control:
		out[str(n.get_path())] = (n as Control).get_global_rect()
	for k in n.get_children():
		_walk(k, out)


func _diff(a: Dictionary, b: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for k in a:
		if not b.has(k) or not a[k].is_equal_approx(b[k]):
			out.append("%s %s -> %s" % [k.get_file(), a[k], b.get(k)])
	for k in b:
		if not a.has(k):
			out.append("new %s" % k.get_file())
	return out
