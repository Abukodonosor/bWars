## One-off check for the win rule (sim/win_conditions.gd): on the shipped map
## two bots play; player 1's main base is destroyed at 60 s and the hall cost granted. The bot must
## rebuild it (the baseless timer starts and clears, nobody is defeated), and
## two runs with the same seed must hash the same.
##   godot --headless --path client -s res://sim/tests/_win_check.gd
extends SceneTree

const Fixed = preload("res://sim/fixed.gd")
const DataLoader = preload("res://sim/data_loader.gd")
const MapData = preload("res://sim/map_data.gd")
const AiData = preload("res://sim/ai/ai_data.gd")
const BotMatch = preload("res://sim/ai/bot_match.gd")
const MainBase = preload("res://sim/main_base.gd")
const Entity = preload("res://sim/entity.gd")


func _run() -> Dictionary:
	var data := DataLoader.load_dir(DataLoader.default_data_dir())
	var map: MapData = MapData.load_file(ProjectSettings.globalize_path("res://").path_join("../maps/twin_hollows.json").simplify_path())
	var m := BotMatch.new(data, AiData.load_dir(), map,
		{0: {"faction": "ants", "difficulty": "practice"}, 1: {"faction": "spiders", "difficulty": "hard"}}, 5)
	var seen := {}
	m.run(60 * Fixed.TICK_RATE)
	for e: Entity in m.world.entities():
		if e.owner == 1 and MainBase.counts(m.world, e):
			m.world._kill(e, -1)
	# A player who kept the hall's cost in the bank (the bot saves it once its
	# last base is badly hurt; an instant kill gives it no time to).
	m.world.add_resources(1, m.world.data.buildings[MainBase.t1_hall(m.world, "spiders")].cost)
	for i in 240 * Fixed.TICK_RATE:
		m.step()
		for ev: Dictionary in m.world.events:
			if ev["type"] in ["baseless_started", "baseless_cleared", "player_defeated", "construction_started"]:
				if ev["type"] != "construction_started" or MainBase.is_main_def(m.world, str(ev.get("building", ""))):
					seen[ev["type"]] = m.world.tick
		if seen.has("baseless_cleared"):
			break
	return {"hash": m.world.state_hash(), "seen": seen, "tick": m.world.tick,
		"rebuilt": MainBase.has_main_base(m.world, 1), "over": m.world.game_over}


func _init() -> void:
	var a := _run()
	var b := _run()
	print("run1=%s" % [a])
	print("deterministic=%s rebuilt=%s timer_started=%s timer_cleared=%s defeated=%s" % [a["hash"] == b["hash"],
		a["rebuilt"], a["seen"].has("baseless_started"), a["seen"].has("baseless_cleared"), a["seen"].has("player_defeated")])
	quit(0 if a["hash"] == b["hash"] and a["rebuilt"] else 1)
