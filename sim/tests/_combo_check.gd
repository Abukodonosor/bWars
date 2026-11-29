## One-off combo check (not a test suite): scripts the concept combo on the
## shipped data and prints what happened. Oil + fire = inferno (spread, mud
## stops it), a Kite Centipede carries a Millipede and drops it, then lures
## melee ants through a burning slick. Runs twice and compares state hashes.
##   godot --headless --path client -s res://sim/tests/_combo_check.gd
extends SceneTree

const Loader = preload("res://sim/data_loader.gd")
const World = preload("res://sim/world.gd")
const Fixed = preload("res://sim/fixed.gd")
const Command = preload("res://sim/command.gd")


func _init() -> void:
	var data = Loader.load_dir(Loader.default_data_dir())
	var a := _run(data, true)
	var b := _run(data, false)
	print("deterministic=%s hash=%d" % [a == b, a])
	quit(0 if a == b else 1)


func _at(x: float, y: float) -> Vector2i:
	return Vector2i(Fixed.from_float(x), Fixed.from_float(y))


func _count(w, types: Array, log_it: bool, seen: Dictionary) -> void:
	for ev: Dictionary in w.events:
		var t: String = ev["type"]
		if t in types:
			seen[t] = int(seen.get(t, 0)) + 1
			if log_it:
				print("  t=%d %s %s" % [w.tick, t, ev])


func _run(data, log_it: bool) -> int:
	var w = World.new(data, 7, 2)
	w.configure_fog({"enabled": false})
	var mortar = w.spawn_unit("centipede_spore_mortar", 0, _at(8, 10))
	var slick = w.spawn_unit("centipede_oil_slick", 0, _at(15, 10))
	var slick2 = w.spawn_unit("centipede_oil_slick", 0, _at(18.5, 10))
	w.spawn_unit("termite_mud_pool", 1, _at(30, 10))
	var wet = w.spawn_unit("centipede_oil_slick", 0, _at(31, 10))
	var foes: Array = []
	for i in 3:
		foes.append(w.spawn_unit("ant_soldier", 1, _at(15 + i * 0.6, 10.5)))
	var glider = w.spawn_unit("centipede_glider", 0, _at(5, 20))
	var tank = w.spawn_unit("centipede_armored_millipede", 0, _at(6, 20))
	var ids: Array[int] = [mortar.id]
	w.issue(Command.cast(0, 0, ids, "centipede_phosphor_glob", -1, _at(15, 10)))
	var g: Array[int] = [glider.id]
	w.issue(Command.cast(0, 0, g, "carry_load", tank.id))
	var types := ["zone_ignited", "zone_extinguished", "zone_burnt_out", "unit_loaded", "unload_started",
		"unit_unloaded", "taunt_applied", "taunt_ended", "died"]
	var seen := {}
	var hp0: int = foes[0].hp
	var dropped := false
	var lured := false
	var lure_slick = null
	var lure_at := -1
	var chasers: Array = []
	var chaser_hp := 0
	for t in 600:
		w.step()
		_count(w, types, log_it, seen)
		if lure_at > 0 and w.tick == lure_at + 10 and log_it:
			for c in chasers:
				print("  chaser %d order=%d goal=%s" % [c.id, c.order, c.target_pos / Fixed.SCALE])
		if not dropped and w.abilities.carry.is_carried(tank):
			dropped = true
			w.issue(Command.cast(w.tick, 0, g, "carry_drop", -1, _at(14, 14)))
		if not lured and seen.has("unit_unloaded"):
			lured = true
			# Light the wet slick on purpose: the mud pool must stop it.
			w.abilities.ignition.ignite(wet, mortar)
			# Fresh melts for the lure: a burning slick between them and the glider.
			lure_slick = w.spawn_unit("centipede_oil_slick", 0, _at(14, 11.5))
			w.abilities.ignition.ignite(lure_slick, mortar)
			for i in 2:
				chasers.append(w.spawn_unit("ant_soldier", 1, _at(13.5 + i, 16.5)))
			lure_at = w.tick + 2
		if lure_at == w.tick:
			w.issue(Command.cast(w.tick, 0, g, "centipede_glider_lure"))
			w.issue(Command.move(w.tick + 1, 0, g, _at(14, 9)))
	if log_it:
		print("ignited=%d burnt_out=%d spread=%s wet_burning=%s" % [seen.get("zone_ignited", 0),
			seen.get("zone_burnt_out", 0), slick2.id, w.abilities.ignition.is_burning(wet.id)])
		print("carry: loaded=%d unloaded=%d tank_at=%s hidden=%s" % [seen.get("unit_loaded", 0),
			seen.get("unit_unloaded", 0), tank.position / Fixed.SCALE, tank.hidden])
		print("blaze: soldier0 hp %d -> %d alive=%s" % [hp0, foes[0].hp, foes[0].alive])
		for c in chasers:
			print("lure: chaser %d hp=%d alive=%s at=%s" % [c.id, c.hp, c.alive, c.position / Fixed.SCALE])
		print("lure: taunts=%d ended=%d" % [seen.get("taunt_applied", 0), seen.get("taunt_ended", 0)])
		print("slick alive=%s deaths=%d" % [slick.alive, seen.get("died", 0)])
	return w.state_hash()
