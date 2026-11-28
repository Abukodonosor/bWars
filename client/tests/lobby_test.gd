## Lobby logic, headless (no window): Quick Match, presets, map change,
## MatchSettings round trip through --lobby, and an 8-player World built from
## the slots on eight_ring with one scheduled bot per Computer slot.
##   godot --headless --path client -s res://tests/lobby_test.gd
extends SceneTree

const SlotOps = preload("res://scripts/ui/lobby/slot_ops.gd")
const MatchSlots = preload("res://sim/match_slots.gd")
const MatchSettings = preload("res://scripts/ui/match_settings.gd")
const Choices = preload("res://scripts/ui/menu_choices.gd")
const LobbyGame = preload("res://scripts/lobby_game.gd")
const MapData = preload("res://sim/map_data.gd")
const MapSetup = preload("res://sim/map_setup.gd")
const World = preload("res://sim/world.gd")
const DataLoader = preload("res://sim/data_loader.gd")
const LobbyScreen = preload("res://scripts/ui/lobby/lobby_screen.gd")
const FactionsList = preload("res://scripts/factions_list.gd")
const SlotRow = preload("res://scripts/ui/lobby/lobby_slot_row.gd")
const TeamBlocks = preload("res://scripts/ui/lobby/lobby_team_blocks.gd")

var fails := 0


func check(c: bool, msg: String) -> void:
	if not c:
		fails += 1
		print("FAIL ", msg)


func _init() -> void:
	var choices := Choices.load_all()
	var maps: Array = choices["maps"]
	var races := FactionsList.races(choices)
	var labels := races.map(func(r: Dictionary) -> String: return r["label"])
	check(labels == ["Ants (Red)", "Ants (Yellow)", "Spiders"], "flat race list: %s" % [labels])
	check(races.all(func(r: Dictionary) -> bool: return r["faction"] != "bees"), "parked bees hidden")
	check(SlotRow.race_index(races, {"faction": "spiders", "species": ""}) == 2, "spiders row shows Spiders")
	var picks := {}
	for sd in 40:
		var one := MatchSlots.resolve([MatchSlots.make_slot(1, "human"), MatchSlots.make_slot(2, "bot")], 2,
			{"ants": ["red_ants", "yellow_ants"], "spiders": []}, sd)
		picks[str(one[1]["species"]) if not str(one[1]["species"]).is_empty() else str(one[1]["faction"])] = true
	check(picks.size() == 3, "Random reaches every flat race: %s" % [picks.keys()])
	var r := SlotOps.quick_match(maps, "2v2", 0, "hard", 3)
	check(not r.has("error"), "quick 2v2: %s" % r.get("error", ""))
	var slots: Array = r.get("slots", [])
	check(MatchSlots.validate(slots, int(r["map"]["players"])).is_empty(), "quick 2v2 valid")
	check(MatchSlots.active(slots).size() == 4, "quick 2v2 has 4 players")
	check(SlotOps.apply_preset(MatchSlots.defaults(2), "3v3") != "", "3v3 does not fit 2 starts")
	var kept := SlotOps.fit_to_map(slots, 2)
	check(kept.size() == 2 and kept[1]["kind"] == slots[1]["kind"], "map change keeps slots")
	var eight := MatchSlots.defaults(8)
	SlotOps.apply_preset(eight, "4v4")
	for i in 8:
		eight[i]["team"] = 1 + i / 2
	check(TeamBlocks.groups(eight).map(func(g: Dictionary) -> int: return g["rows"].size()) == [2, 2, 2, 2], "8 in 4 teams: 4 blocks of 2")
	var two := MatchSlots.defaults(4)
	SlotOps.apply_preset(two, "2v2")
	check(TeamBlocks.groups(two).size() == 2, "2v2: two blocks")
	var ffa := SlotOps.quick_match(maps, "FFA", 8, "easy", 5)
	check(TeamBlocks.groups(ffa["slots"]).size() == 8, "FFA: one block per player")
	check(not ffa.has("error") and str(ffa["map"]["id"]) == "eight_ring", "FFA 8 picks eight_ring")
	var s := MatchSettings.new()
	s.players = ffa["slots"]
	var back = MatchSettings.from_dict(s.to_dict())
	check(back.players == s.players, "settings round trip")
	var flag := ""
	for a in s.to_args():
		if a.begins_with("--lobby="):
			flag = a.trim_prefix("--lobby=")
	var data = DataLoader.load_dir(ProjectSettings.globalize_path("res://").path_join("../data").simplify_path())
	var map: MapData = MapData.load_file(str(ffa["map"]["path"]))
	var lobby := LobbyGame.resolve(flag, data, map, 11)
	check(lobby.size() == 8, "8 resolved players")
	var species: Array[String] = []
	var factions := LobbyGame.factions(lobby, species)
	var w: World = World.new(data, 11, lobby.size())
	LobbyGame.apply(w, lobby)
	var res := MapSetup.populate(w, map, factions, MapSetup.read_faction_starts(
		ProjectSettings.globalize_path("res://").path_join("../data").simplify_path()))
	check((res["errors"] as Array).is_empty(), "populate: %s" % [res["errors"]])
	var sched = LobbyGame.make_bots(w, map, lobby, 11)
	check(sched.bots.size() == 7, "7 bots")
	check(sched.due(0).size() <= 2 and sched.due(1).size() <= 2, "round robin: at most 2 bots a tick")
	var t0 := Time.get_ticks_msec()
	for i in 200:
		sched.think(w.tick)
		w.step()
	print("8p x 200 ticks: %d ms" % (Time.get_ticks_msec() - t0))
	check(not w.game_over, "match still running")
	_ui.call_deferred(choices)


## The real screen, headless: builds, survives edits, fits the 1600x900 canvas.
func _ui(choices: Dictionary) -> void:
	var screen = LobbyScreen.new()
	root.add_child(screen)
	screen.setup(choices)
	for m: Dictionary in choices["maps"]:
		if m["id"] == "eight_ring":
			screen._use_map(m, screen.slots)
	screen._fill()
	screen._balance()
	screen.selected = 3
	screen._place_selected(5)
	await process_frame
	await process_frame
	var box = screen.options_box
	box._toggle.button_pressed = false
	await process_frame
	var closed: Vector2 = screen.get_node("Margin").get_combined_minimum_size()
	box._toggle.button_pressed = true
	await process_frame
	check(box._controls.size() == 10, "advanced shows every option at once (%d)" % box._controls.size())
	screen._handicap_all(70)
	check(screen.slots.all(func(x: Dictionary) -> bool: return int(x["handicap_hp_pct"]) == 70), "handicap for all slots")
	var need: Vector2 = screen.get_node("Margin").get_combined_minimum_size()
	check(need == closed, "advanced toggle does not move the layout (%s vs %s)" % [need, closed])
	print("lobby min size with 8 slots: %s" % need)
	check(need.x <= 1600 and need.y <= 900, "lobby fits 1600x900 (%s)" % need)
	check(screen.reason().is_empty(), "filled 8-slot lobby can start: %s" % screen.reason())
	check(int(screen.slots[3]["start_location"]) == 5, "map click places the selected slot")
	print("lobby_test: %s" % ("OK" if fails == 0 else "%d failed" % fails))
	quit(0 if fails == 0 else 1)
