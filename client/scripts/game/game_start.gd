## Match start for game.gd: launch flags, the data, the map or demo World,
## its rules, sides, terrain, props, bots and a pending sandbox snapshot.
##
## Launch options (the editor's "Play from here" uses the same flags):
##   godot --path client res://scenes/main.tscn -- --map=<map.json> --you=<faction|species>
##         --ai=<faction|species> [--focus=x,y] [--sandbox] [--seed=N] [--no-ai] [--smartcast]
##         [--difficulty=practice|passive|easy|medium|hard|brutal] [--personality=balanced|rusher|turtle|macro|harasser]
##         [--bot-log]  (enemy bot decisions to user://bot_log.txt; also settings.cfg [bot] log=true)
##         [--speed=slow|normal|fast|faster]  (default: user://settings.cfg, else faster)
##         [--fog=normal|explored|off] (default: user://settings.cfg [fog] mode, else normal)
##         [--no-reveal]  (official versus: the F7 / eye toggle may not reveal the map)
##         [--rules=<json match options>] [--spectate]
## --rules overrides the classic match options (sim/rules.gd, docs/OPTIONS.md);
## --spectate lets a second bot play your side.
##         [--arena]  Demo / Sandbox: maps/demo_arena.json (unless --map), a sandbox
##                    World (debug commands on) and the sandbox panel (Ctrl+Shift+D)
##         [--tour]   Watch demo: plays tools/demo_script.json, Esc skips
## A species id (red_ants, yellow_ants) picks its faction plus that species'
## buildings. Player 0 is you, player 1 the AI. The start menu
## (scenes/start_menu.tscn) hands its MatchSettings to the MatchLauncher autoload
## (scripts/match_launcher.gd), which owns the flags read here.
## Without --map the game opens maps/twin_hollows.json in sandbox mode, or the
## built-in demo base if no map is found (--demo forces it).
extends RefCounted

const Game = preload("res://scripts/game.gd")
const FactionsList = preload("res://scripts/factions_list.gd")
const DataLoader = preload("res://sim/data_loader.gd")
const GameData = preload("res://sim/game_data.gd")
const World = preload("res://sim/world.gd")
const Fixed = preload("res://sim/fixed.gd")
const EntityViews = preload("res://scripts/entity_views.gd")
const MapData = preload("res://sim/map_data.gd")
const MapSetup = preload("res://sim/map_setup.gd")
const Rules = preload("res://sim/rules.gd")
const Tuning = preload("res://sim/tuning.gd")
const Launcher = preload("res://scripts/match_launcher.gd")
const TerrainRenderer = preload("res://editor/map/terrain_renderer.gd")
const ObjectVisuals = preload("res://editor/map/object_visuals.gd")
const PropField = preload("res://scripts/props/prop_field.gd")
const PropHover = preload("res://scripts/props/prop_hover.gd")
const TerrainFrames = preload("res://scripts/terrain_frames/terrain_frames.gd")
const RenderSettings = preload("res://scripts/render_settings.gd")
const Playtest = preload("res://editor/playtest/playtest.gd")
const LobbyGame = preload("res://scripts/lobby_game.gd")
const Sandbox = preload("res://sim/sandbox.gd")
const DemoTourPlayer = preload("res://scripts/demo_tour_player.gd")
const Bot = preload("res://sim/ai/bot.gd")
const BotLogFile = preload("res://scripts/bot_log_file.gd")
const OpponentSetup = preload("res://scripts/ui/opponent_setup.gd")

const FIXTURE_DIR := "res://sim/tests/fixtures"
const DEFAULT_MAP := "../maps/twin_hollows.json"
const ARENA_MAP := "../maps/demo_arena.json"
## Watch demo and Demo / Sandbox ignore --rules: their own fixed settings.
const SANDBOX_RULES := {"raids": "off"}

## The match (game.gd).
var g: Node3D

var _data_source := ""
var _restore_message := ""
var _args: PackedStringArray:
	get: return g._args
	set(value): g._args = value
var world: World:
	get: return g.world
	set(value): g.world = value
var opts: Dictionary:
	get: return g.opts
var map: MapData:
	get: return g.map
	set(value): g.map = value
var ai: Bot:
	get: return g.ai
	set(value): g.ai = value
var ai_self: Bot:
	get: return g.ai_self
	set(value): g.ai_self = value
var lobby: Array:
	get: return g.lobby
	set(value): g.lobby = value
var bot_scheduler: RefCounted:
	get: return g.bot_scheduler
	set(value): g.bot_scheduler = value
var terrain: Node3D:
	get: return g.terrain
	set(value): g.terrain = value
var species: Array[String]:
	get: return g.species
var _creep_levels: Dictionary:
	get: return g._creep_levels
var camera_rig: Node3D:
	get: return g.camera_rig


func _init(game: Node3D) -> void:
	g = game


func _parse_args() -> void:
	var args := Game.test_args if not Game.test_args.is_empty() else (
		Launcher.args() if not Launcher.args().is_empty() else OS.get_cmdline_user_args())
	_args = args
	for a in args:
		var kv := a.trim_prefix("--").split("=", true, 1)
		var k := kv[0]
		if not opts.has(k):
			push_warning("unknown option --%s" % k)
			continue
		if kv.size() == 1:
			opts[k] = true
		elif opts[k] is int:
			opts[k] = kv[1].to_int()
		else:
			opts[k] = kv[1]
	if bool(opts["tour"]):
		# The tour script fixes map, sides and seed, and nothing else plays.
		var script := DemoTourPlayer.read_script()
		opts["map"] = _repo_path("../maps/%s.json" % str(script.get("map", "demo_arena")))
		opts["you"] = str(script.get("you", "red_ants"))
		opts["ai"] = str(script.get("ai", "spiders"))
		opts["seed"] = int(script.get("seed", Game.MATCH_SEED))
		opts["no-ai"] = true
		opts["sandbox"] = false
		# The script picks the fog mode ("normal": it reveals the map itself and
		# drops the reveal for its fog scene); without one, fog stays off.
		opts["fog"] = str(script.get("fog", "off"))
	elif bool(opts["arena"]):
		if str(opts["map"]).is_empty():
			opts["map"] = _repo_path(ARENA_MAP)
		if not Array(_args).any(func(a: String) -> bool: return a.begins_with("--you")):
			opts["you"] = "red_ants"
		# Both sides get their mutation buildings, as a quick skirmish does.
		opts["sandbox"] = true


## The map to load, or "" for the demo base.
func _map_path() -> String:
	if Game.force_demo or bool(opts["demo"]):
		return ""
	var path := str(opts["map"])
	if path.is_empty():
		path = ProjectSettings.globalize_path("res://").path_join(DEFAULT_MAP).simplify_path()
		if not FileAccess.file_exists(path):
			return ""
		# A plain launch is a quick skirmish: give both sides their mutation
		# buildings, as the editor's Play does by default.
		opts["sandbox"] = true
	return path


## Builds the World from an editor map. Returns "" or an error to show.
func _setup_map_match(data: GameData, path: String) -> String:
	map = MapData.load_file(path)
	if not map.is_valid():
		var err: String = map.errors[0] if not map.errors.is_empty() else "invalid map"
		map = null
		return err
	# Random picks from the one playable race list (factions_list.gd).
	var enemy_sides := FactionsList.side_values(data)
	OpponentSetup.resolve_random(opts, enemy_sides, int(opts["seed"]))
	var factions := {Game.LOCAL_PLAYER: str(opts["you"]), Game.AI_PLAYER: str(opts["ai"])}
	lobby = LobbyGame.resolve(str(opts["lobby"]), data, map, int(opts["seed"]))
	if not lobby.is_empty():
		factions = LobbyGame.factions(lobby, species)
	for p: int in factions:
		# A species pick (red_ants) plays its faction with the species' buildings.
		if data.species.has(factions[p]):
			species[p] = factions[p]
			factions[p] = str(data.species[factions[p]])
		if not data.factions.has(factions[p]):
			map = null
			return "unknown faction '%s'" % factions[p]
	g.match_end.factions = factions
	world = World.new(data, int(opts["seed"]), maxi(map.players, 2) if lobby.is_empty() else lobby.size(),
		bool(opts["arena"]) or bool(opts["tour"]))
	world.set_rules(_match_rules())
	LobbyGame.apply(world, lobby)
	# populate() also installs the terrain grid (water/cliffs, diggable).
	var res := MapSetup.populate(world, map, factions, MapSetup.read_faction_starts(DataLoader.default_data_dir()))
	for e: String in res["errors"]:
		push_warning("map: %s" % e)
	_link_map_tunnels(res["entity_ids"])
	var camp_level := {}
	for c in map.creep_camps:
		camp_level[c["id"]] = int(c.get("level", 1))
	for u in map.units:
		if u.has("camp") and res["entity_ids"].has(u["id"]):
			_creep_levels[int(res["entity_ids"][u["id"]])] = camp_level.get(u["camp"], 1)
	if bool(opts["sandbox"]):
		Playtest.add_sandbox_buildings(world, map, factions)
	var size := map.world_size()
	world.map_bounds = Rect2i(0, 0, Fixed.from_float(size.x), Fixed.from_float(size.y))
	camera_rig.bounds = Rect2(Vector2.ZERO, size)
	# Terrain replaces the flat demo ground; heights flow through one hook.
	g.get_node("Ground").visible = false
	terrain = TerrainRenderer.new()
	g.add_child(terrain)
	terrain.set_map(map)
	var m := map
	EntityViews.height_at = func(x: float, z: float) -> float: return m.height_at(Vector2(x, z))
	camera_rig.height_at = EntityViews.height_at
	camera_rig.terrain_ray = func(o: Vector3, d: Vector3) -> Variant: return terrain.raycast(o, d)
	# Ambient props as MultiMeshes (client/scripts/props); other kinds one node each.
	var props := PropField.new()
	g.add_child(props)
	for d in props.build(map.doodads, func(p: Vector2) -> float: return m.height_at(p), RenderSettings.current_level):
		var v: Node3D = ObjectVisuals.make_doodad(str(d["doodad"]), float(d.get("scale", 1.0)))
		v.position = Vector3(d["x"], map.height_at(Vector2(d["x"], d["y"])), d["y"])
		v.rotation.y = -deg_to_rad(float(d.get("facing", 0.0)))
		g.add_child(v)
	# Name plate over the big props that wall the map ("Giant Toadstool").
	var prop_hover := PropHover.new()
	prop_hover.terrain_ray = camera_rig.terrain_ray
	prop_hover.busy = func(p: Vector2) -> bool: return (g.hud != null and g.hud.is_over_hud(p)) \
		or (g.hover != null and g.hover.hovered_id >= 0)
	g.add_child(prop_hover)
	prop_hover.set_props(map.doodads)
	# Soft ground guides (tracks, slopes, zones): visual only, nothing blocks.
	var frames := TerrainFrames.new()
	g.add_child(frames)
	frames.build(map.frames, func(p: Vector2) -> float: return m.height_at(p), RenderSettings.current_level)
	if bool(opts["arena"]) and not Game.pending_snapshot.is_empty():
		var snap := Game.pending_snapshot
		Game.pending_snapshot = {}
		var err := Sandbox.restore(world, snap)
		if not err.is_empty():
			push_warning("sandbox snapshot: %s" % err)
		_restore_message = "Snapshot loaded (%d:%02d)" % [world.tick / World.TICK_RATE / 60, world.tick / World.TICK_RATE % 60] \
			if err.is_empty() else "Snapshot did not match this arena: %s" % err
	if not lobby.is_empty():
		bot_scheduler = LobbyGame.make_bots(world, map, lobby, int(opts["seed"]))
		return ""
	# No --difficulty: the bot's default (Medium, shown as Normal).
	if not bool(opts["no-ai"]):
		var difficulty := str(opts["difficulty"])
		ai = Playtest.make_bot(world, map, Game.AI_PLAYER, Game.LOCAL_PLAYER, difficulty, str(opts["personality"]),
			str(factions[Game.AI_PLAYER]), species[Game.AI_PLAYER], int(opts["seed"]))
		if BotLogFile.wanted(bool(opts["bot-log"])):
			BotLogFile.start(ai)
		if bool(opts["spectate"]):
			ai_self = Playtest.make_bot(world, map, Game.LOCAL_PLAYER, Game.AI_PLAYER, difficulty, str(opts["personality"]),
				str(factions[Game.LOCAL_PLAYER]), species[Game.LOCAL_PLAYER], int(opts["seed"]) + 1)
	return ""


## Map tunnel pairs: both ends share tunnel_id and name each other in
## linked_to (map object ids), which populate() maps to sim entity ids.
func _link_map_tunnels(entity_ids: Dictionary) -> void:
	for b in map.buildings:
		if not b.has("tunnel_id") or not b.has("linked_to"):
			continue
		var a := world.get_entity(int(entity_ids.get(b["id"], -1)))
		var c := world.get_entity(int(entity_ids.get(b["linked_to"], -1)))
		if a == null or c == null or a.id > c.id:
			continue
		if world.data.buildings[a.type_id].is_tunnel() and world.data.buildings[c.type_id].is_tunnel():
			world.link_tunnels(a, c)
		else:
			push_warning("map: tunnel %s links a building without a tunnel" % b["id"])


func _map_focus() -> Vector3:
	var p := Playtest.start_of(map, Game.LOCAL_PLAYER)
	var parts := str(opts["focus"]).split(",")
	if parts.size() == 2:
		p = Vector2(parts[0].to_float(), parts[1].to_float())
	return Vector3(p.x, 0, p.y)


## Prefers the shared data/ folder; falls back to test fixtures when it is
## missing or invalid so the client always starts.
func _load_data() -> GameData:
	var dir := DataLoader.default_data_dir()
	var data := DataLoader.load_dir(dir)
	if data.is_valid() and not data.factions.is_empty():
		_data_source = dir.get_file()
		return data
	push_warning("data/ not usable (%d errors), using test fixtures. First: %s" % [data.errors.size(),
		data.errors[0] if not data.errors.is_empty() else "no factions"])
	_data_source = "test fixtures"
	return DataLoader.load_dir(ProjectSettings.globalize_path(FIXTURE_DIR))


## Match options: --rules over the classic game; Watch demo and Demo /
## Sandbox use their own fixed settings.
func _match_rules() -> Rules:
	if bool(opts["tour"]):
		return Rules.new()
	if bool(opts["arena"]):
		return Rules.from_dict(SANDBOX_RULES)
	var r: Rules = Rules.from_flag(str(opts["rules"]))
	# --tuning=path.json (sim/tuning.gd, docs/TUNING.md) on top of --rules.
	if not str(opts["tuning"]).is_empty():
		r.apply_overrides(Tuning.rules_patch_from_file(str(opts["tuning"])))
	return r


static func _repo_path(rel: String) -> String:
	return ProjectSettings.globalize_path("res://").path_join(rel).simplify_path()
