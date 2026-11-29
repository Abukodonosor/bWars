## One-off surround check (not a test suite): six soldiers Surround an enemy,
## the enemy then tries to walk away (should not move), ring members die
## (the ring re-forms with gaps; with two left the enemy is freed and walks). Runs
## twice and compares state hashes.
##   godot --headless --path client -s res://sim/tests/_surround_check.gd
extends SceneTree

const Loader = preload("res://sim/data_loader.gd")
const World = preload("res://sim/world.gd")
const Fixed = preload("res://sim/fixed.gd")
const Command = preload("res://sim/command.gd")

const UNIT := "ant_soldier"


func _init() -> void:
	var data = Loader.load_dir(Loader.default_data_dir())
	var a := _run(data, true)
	var b := _run(data, false)
	print("hash1=%d hash2=%d deterministic=%s" % [a, b, a == b])
	quit(0 if a == b else 1)


func _at(x: float, y: float) -> Vector2i:
	return Vector2i(Fixed.from_float(x), Fixed.from_float(y))


func _f(p: Vector2i) -> String:
	return "(%.2f, %.2f)" % [Fixed.to_float(p.x), Fixed.to_float(p.y)]


func _events(w, log_it: bool) -> void:
	if not log_it:
		return
	for ev: Dictionary in w.events:
		if ev["type"] in ["unit_encircled", "unit_freed", "rejected"]:
			print("  t=%d %s" % [w.tick, ev])


func _steps(w, n: int, log_it: bool) -> void:
	for i in n:
		w.step()
		_events(w, log_it)


func _run(data, log_it: bool) -> int:
	var w = World.new(data, 11, 2)
	w.configure_fog({"enabled": false})
	var t = w.spawn_unit(UNIT, 1, _at(20, 20))
	t.hp = 1_000_000
	var ring: Array = []
	var ids: Array[int] = []
	for i in 6:
		var u = w.spawn_unit(UNIT, 0, _at(14 + i * 1.2, 14 + (i % 2) * 0.7))
		u.hp = 1_000_000
		ring.append(u)
		ids.append(u.id)
	w.step()  # sight is computed on the first tick
	w.issue(Command.surround(w.tick, 0, ids, t.id))
	_steps(w, 120, log_it)
	var gaps: Array[String] = []
	for u in ring:
		gaps.append("%.2f" % Fixed.to_float(Fixed.dist(u.position, t.position)))
	if log_it:
		print("ring formed: dist %s  encircled=%s pct=%d isolated=%s" % [", ".join(gaps), t.encircled, t.encircle_pct, t.isolated])
	var before: Vector2i = t.position
	var tid: Array[int] = [t.id]
	w.issue(Command.move(w.tick, 1, tid, _at(40, 20)))
	_steps(w, 80, log_it)
	if log_it:
		print("escape try: moved %.2f  can_move=%s order=%d encircled=%s" % [Fixed.to_float(Fixed.dist(before, t.position)),
			not t.encircled, t.order, t.encircled])
	for k in 3:
		w._kill(ring[k], -1)
	_steps(w, 40, log_it)
	if log_it:
		print("3 of 6 left: pct=%d encircled=%s" % [t.encircle_pct, t.encircled])
	w._kill(ring[3], -1)
	_steps(w, 40, log_it)
	before = t.position
	w.issue(Command.move(w.tick, 1, tid, _at(40, 20)))
	_steps(w, 80, log_it)
	if log_it:
		print("2 of 6 left: pct=%d encircled=%s moved %.2f to %s" % [t.encircle_pct, t.encircled,
			Fixed.to_float(Fixed.dist(before, t.position)), _f(t.position)])
	return w.state_hash()
