## Headless game simulator: full AI-vs-AI matches on every shipped map, for
## every faction pair (mirrors included) and several seeds, with invariants
## checked every tick (sim_invariants.gd), then
##   - determinism: the same match run twice gives the same hash every
##     HASH_EVERY ticks,
##   - replay round trip: the command log recorded from the AIs, fed to a
##     fresh world with no AI, reproduces the same hashes,
##   - win/lose resolves within the tick cap (reported, not a failure: the
##     placeholder AI is not strong enough to always finish),
##   - per-tick wall time (slow ticks are reported).
## Heavy: not part of run_tests.gd. Run it on purpose:
##   godot --headless --path client -s res://sim/tests/sim_matches.gd -- \
##       [seeds=1,2,3] [ticks=12000] [maps=twin_hollows] [factions=ants,spiders] \
##       [replay=1] [out=/path/report.md]
## Exits 1 on any hard violation, desync or replay mismatch; prints findings.
## AI: the combat bot (sim/ai/bot.gd, docs/BOT.md) on both sides;
## difficulty=<name> picks its level (default: the bot's own default).
extends SceneTree

const DataLoader = preload("res://sim/data_loader.gd")
const GameData = preload("res://sim/game_data.gd")
const World = preload("res://sim/world.gd")
const Command = preload("res://sim/command.gd")
const Fixed = preload("res://sim/fixed.gd")
const MapData = preload("res://sim/map_data.gd")
const MapSetup = preload("res://sim/map_setup.gd")
const Invariants = preload("sim_invariants.gd")
const Paths = preload("res://editor/core/paths.gd")
const Playtest = preload("res://editor/playtest/playtest.gd")
const Bot = preload("res://sim/ai/bot.gd")

const HASH_EVERY := 200
## A tick slower than this is reported (budget: 50 ms is one frame at 20 Hz).
const SLOW_TICK_US := 50_000

var opts := {"seeds": "1,2,3", "ticks": "12000", "maps": "", "factions": "", "replay": "1", "out": "", "difficulty": ""}
var data: GameData
var faction_starts: Dictionary


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		if kv.size() == 2 and opts.has(kv[0]):
			opts[kv[0]] = kv[1]
	quit(run_all())


func run_all() -> int:
	data = DataLoader.load_dir(Paths.data_dir())
	if not data.is_valid():
		printerr("data invalid: %s" % [data.errors])
		return 1
	faction_starts = MapSetup.read_faction_starts(Paths.data_dir())
	var maps := _maps()
	var factions := _factions()
	var seeds: Array[int] = []
	for s in str(opts["seeds"]).split(",", false):
		seeds.append(int(s))
	var lines: Array[String] = ["# Simulated matches", "",
		"| map | p0 | p1 | seed | result | ticks | violations | findings | desync | replay | max tick ms | avg tick ms |",
		"|---|---|---|---|---|---|---|---|---|---|---|---|"]
	var details: Array[String] = []
	var bad := 0
	for map_path in maps:
		var map: MapData = MapData.load_file(map_path)
		if map == null or not map.errors.is_empty():
			details.append("- %s: does not load: %s" % [map_path, map.errors if map != null else []])
			bad += 1
			continue
		for f0 in factions:
			for f1 in factions:
				for s in seeds:
					var r := _match(map, f0, f1, s)
					var hard: int = r["violations"].size() + (1 if r["desync"] else 0) + (1 if r["replay_bad"] else 0)
					bad += hard
					lines.append("| %s | %s | %s | %d | %s | %d | %d | %d | %s | %s | %.1f | %.2f |" % [map.id, f0, f1, s,
						r["result"], r["ticks"], r["violations"].size(), r["findings"].size(),
						"YES" if r["desync"] else "no", r["replay"], r["max_us"] / 1000.0, r["avg_us"] / 1000.0])
					var tag := "%s %s vs %s seed %d" % [map.id, f0, f1, s]
					print("%s: %s in %d ticks, %d violations, %d findings%s" % [tag, r["result"], r["ticks"],
						r["violations"].size(), r["findings"].size(), " DESYNC" if r["desync"] else ""])
					for v: String in r["violations"]:
						details.append("- VIOLATION %s: %s" % [tag, v])
					for f: String in r["findings"]:
						details.append("- finding %s: %s" % [tag, f])
					for reason: String in r["rejections"]:
						details.append("- AI command rejected %s: '%s' x%d" % [tag, reason, r["rejections"][reason]])
	lines.append("")
	lines.append_array(details)
	var report := "\n".join(lines) + "\n"
	print(report)
	if not str(opts["out"]).is_empty():
		var f := FileAccess.open(str(opts["out"]), FileAccess.WRITE)
		if f != null:
			f.store_string(report)
	return 0 if bad == 0 else 1


func _maps() -> Array[String]:
	var out: Array[String] = []
	var want := str(opts["maps"]).split(",", false)
	for f in DirAccess.get_files_at(Paths.maps_dir()):
		if f.get_extension() == "json" and (want.is_empty() or want.has(f.get_basename())):
			out.append(Paths.maps_dir().path_join(f))
	out.sort()
	return out


func _factions() -> Array[String]:
	var out: Array[String] = []
	var want := str(opts["factions"]).split(",", false)
	for id: String in data.factions:
		if faction_starts.has(id) and (want.is_empty() or want.has(id)):
			out.append(id)
	out.sort()
	return out


## A fresh world for the match (same setup the editor's "Play from here" and
## the client's map mode use, with the sandbox mutation buildings the
## placeholder AI needs).
func _setup(map: MapData, f0: String, f1: String, seed_value: int) -> World:
	var w := World.new(data, seed_value, maxi(map.players, 2))
	var factions := {0: f0, 1: f1}
	MapSetup.populate(w, map, factions, faction_starts)
	Playtest.add_sandbox_buildings(w, map, factions)
	var size := map.world_size()
	w.map_bounds = Rect2i(0, 0, Fixed.from_float(size.x), Fixed.from_float(size.y))
	return w


func make_ai(w: World, map: MapData, player: int):
	var enemy := Playtest.start_of(map, 1 - player)
	var bot_opts := {"enemy_start": Vector2i(Fixed.from_float(enemy.x), Fixed.from_float(enemy.y))}
	if not str(opts["difficulty"]).is_empty():
		bot_opts["difficulty"] = str(opts["difficulty"])
	return Bot.new(w, player, bot_opts)


## Plays one match with both AIs; returns its hashes and command log too.
func _play(map: MapData, f0: String, f1: String, seed_value: int, cap: int, check: bool) -> Dictionary:
	var w := _setup(map, f0, f1, seed_value)
	var ais := [make_ai(w, map, 0), make_ai(w, map, 1)]
	var inv: Invariants = Invariants.new(w) if check else null
	var cmds: Array = []
	var hashes: Array[int] = []
	var rejections := {}
	var max_us := 0
	var total_us := 0
	var last_seq := -1
	while w.tick < cap and not w.game_over:
		for ai in ais:
			ai.think()
		# Record what the AIs issued this tick (pushed, not yet applied).
		for c: Command in w.queue._pending:
			if c.seq > last_seq:
				cmds.append(c)
				last_seq = c.seq
		var t0 := Time.get_ticks_usec()
		w.step()
		var dt := Time.get_ticks_usec() - t0
		max_us = maxi(max_us, dt)
		total_us += dt
		if inv != null:
			inv.check_tick()
			if dt > SLOW_TICK_US:
				inv.findings.append("t%d slow tick %.1f ms (%d entities)" % [w.tick, dt / 1000.0, w.entities().size()])
		for ev in w.events:
			if ev["type"] == "rejected" and int(ev.get("player", -1)) in [0, 1]:
				rejections[ev["reason"]] = int(rejections.get(ev["reason"], 0)) + 1
		if w.tick % HASH_EVERY == 0:
			hashes.append(w.state_hash())
	hashes.append(w.state_hash())
	return {"world": w, "hashes": hashes, "log": cmds, "inv": inv, "rejections": rejections,
		"max_us": max_us, "avg_us": float(total_us) / maxi(1, w.tick)}


## Re-feeds a recorded command log to a fresh world with no AI.
func _replay(map: MapData, f0: String, f1: String, seed_value: int, cmds: Array, end_tick: int) -> Array[int]:
	var w := _setup(map, f0, f1, seed_value)
	var hashes: Array[int] = []
	var i := 0
	while w.tick < end_tick and not w.game_over:
		while i < cmds.size() and (cmds[i] as Command).tick <= w.tick:
			w.issue(_copy(cmds[i]))
			i += 1
		w.step()
		if w.tick % HASH_EVERY == 0:
			hashes.append(w.state_hash())
	hashes.append(w.state_hash())
	return hashes


static func _copy(c: Command) -> Command:
	var n := Command.new()
	for p in ["type", "tick", "player", "target_pos", "target_id", "mutation_id", "aspect", "type_id", "ability_id",
			"queued", "keep_pace"]:
		n.set(p, c.get(p))
	n.unit_ids = c.unit_ids.duplicate()
	n.rally = c.rally.duplicate(true)
	return n


func _match(map: MapData, f0: String, f1: String, seed_value: int) -> Dictionary:
	var cap := int(opts["ticks"])
	var a := _play(map, f0, f1, seed_value, cap, true)
	var b := _play(map, f0, f1, seed_value, cap, false)
	var w: World = a["world"]
	var inv: Invariants = a["inv"]
	var result := "draw (cap)"
	if w.game_over:
		result = "p%d wins" % w.winner if w.winner >= 0 else "draw"
	else:
		inv.findings.append("no result within %d ticks (%d s)" % [cap, cap / Fixed.TICK_RATE])
	var replay := "skipped"
	var replay_bad := false
	if str(opts["replay"]) != "0":
		var r := _replay(map, f0, f1, seed_value, a["log"], w.tick)
		replay_bad = r != a["hashes"]
		replay = "MISMATCH" if replay_bad else "ok (%d cmds)" % a["log"].size()
	return {"result": result, "ticks": w.tick, "violations": inv.violations, "findings": inv.findings,
		"desync": a["hashes"] != b["hashes"], "replay": replay, "replay_bad": replay_bad,
		"rejections": a["rejections"], "max_us": a["max_us"], "avg_us": a["avg_us"]}
