## How a match ends on screen, fed with every step's sim events
## (game_events.gd). Why the end screen used to stay unseen: it sat in the
## HUD tree below widgets added later (top strip, hero column, player list,
## pause menu), and a player knocked out while others played on got nothing
## at all until the very last team fell. Now:
##   player_defeated (local, match goes on)  DEFEAT at once; allies play on,
##                                            the sim keeps running
##   game_over / match_over                  the final result (a knocked-out
##                                            player whose team won: VICTORY)
##   match_over with an error reason         MATCH ENDED: error: <reason>
##   baseless_started / _tick / _cleared     top-bar countdown, warning, ping
## The end screen goes on its own CanvasLayer above the whole HUD. Orders
## stop and the camera slows once the local player is out. Demo tours and
## sandboxes never end (the sim does not decide them).
extends RefCounted

const Game = preload("res://scripts/game.gd")
const World = preload("res://sim/world.gd")
const Command = preload("res://sim/command.gd")
const SimContract = preload("res://scripts/sim_contract.gd")
const MatchStats = preload("res://scripts/match_stats.gd")
const StatusBadge = preload("res://scripts/ui/match_status_badge.gd")
const EntityViews = preload("res://scripts/entity_views.gd")
const IconLibrary = preload("res://scripts/ui/icon_library.gd")
const FactionsList = preload("res://scripts/factions_list.gd")
const LobbyGame = preload("res://scripts/lobby_game.gd")
const Launcher = preload("res://scripts/match_launcher.gd")

const LAYER := 20
const CAMERA_SLOW := 0.4
const FINAL_EVENTS := ["game_over", "match_over"]

var g: Node3D
var stats := MatchStats.new()
## player -> faction id (game_start.gd fills it).
var factions: Dictionary = {}
## True once the match is over for the local player: no more orders.
var locked := false
var badge: Label
var _final_shown := false


func _init(game: Node3D) -> void:
	g = game


func setup() -> void:
	var hud: CanvasLayer = g.hud
	var layer := CanvasLayer.new()
	layer.name = "EndLayer"
	layer.layer = LAYER
	hud.add_child(layer)
	hud.end_screen.reparent(layer, false)
	var es: Control = hud.end_screen
	es.main_menu.connect(g._back_to_menu)
	es.keep_watching.connect(g._update_mouse_mode)
	es.play_again.connect(func() -> void: g.get_tree().change_scene_to_file(Launcher.GAME_SCENE))
	es.back_to_lobby.connect(_to_lobby)
	badge = StatusBadge.attach(hud)


func _active() -> bool:
	return g.world != null and not g.world.sandbox and g.tour_player == null


func on_events(events: Array) -> void:
	if not _active():
		return
	stats.on_events(g.world, events)
	var final := events.any(func(ev: Dictionary) -> bool: return FINAL_EVENTS.has(ev["type"]))
	for ev: Dictionary in events:
		var p := int(ev.get("player", -1))
		match str(ev["type"]):
			"player_defeated":
				if p == Game.LOCAL_PLAYER and not final and not locked:
					_show("defeat", str(ev.get("reason", "Your colony has been destroyed. Your allies play on.")))
				elif p != Game.LOCAL_PLAYER:
					g.hud.show_message("%s has been defeated" % player_name(p), 4.0)
			"game_over", "match_over":
				if not _final_shown:
					_final_shown = true
					var err := str(ev.get("error", ""))
					if str(ev.get("result", "")) == "error" or not err.is_empty():
						_show("error", err if not err.is_empty() else str(ev.get("reason", "")))
					else:
						_show(_result(ev), str(ev.get("reason", "")))
			"baseless_started", "baseless_tick":
				if p == Game.LOCAL_PLAYER:
					_baseless(ev, ev["type"] == "baseless_started")
			"baseless_cleared":
				if p == Game.LOCAL_PLAYER:
					badge.clear_baseless()
					g.hud.show_message("Base rebuilt: you are back in the match", 4.0)


func _result(ev: Dictionary) -> String:
	var w: World = g.world
	if w.victory != null and w.game_over:
		return w.victory.result_for(Game.LOCAL_PLAYER)
	var winners: Array = ev.get("winners", [])
	if winners.is_empty():
		return "draw"
	return "victory" if winners.has(Game.LOCAL_PLAYER) else "defeat"


## Seconds left from the event: seconds_left, or ticks_left / TICK_RATE.
static func seconds_of(ev: Dictionary) -> float:
	if ev.has("seconds_left"):
		return float(ev["seconds_left"])
	if ev.has("ticks_left"):
		return float(ev["ticks_left"]) / World.TICK_RATE
	return -1.0


func _baseless(ev: Dictionary, started: bool) -> void:
	var secs := seconds_of(ev)
	if secs >= 0.0:
		badge.start_baseless(secs)
	if not started:
		return
	var s := maxi(0, int(secs))
	g.hud.show_message("Your last base is gone: build a new one within %d:%02d or you lose" % [s / 60, s % 60], 6.0)
	g.hud.message_label.add_theme_color_override("font_color", StatusBadge.RED)
	var at: Variant = ev.get("pos")
	if at is Vector2i:
		g.hud.minimap.ping(EntityViews.to_3d(at), StatusBadge.RED)
	elif g.camera_rig != null:
		g.hud.minimap.ping(g.camera_rig.global_position, StatusBadge.RED)


## Surrender from the pause menu: the sim command when BC's rules have it,
## else the match simply ends here for the local player (sim paused).
func surrender() -> void:
	if locked:
		return
	var cmd: Variant = SimContract.command("surrender", [g.world.tick + 1, Game.LOCAL_PLAYER])
	if cmd != null:
		g.game_orders._issue([cmd] as Array[Command])
	else:
		g.sim_paused = true
		_show("defeat", "You surrendered.")


## A client-side failure that stops the match (map, data, desync).
func end_with_error(reason: String) -> void:
	_final_shown = true
	g.sim_paused = true
	_show("error", reason)


func _show(result: String, reason: String) -> void:
	locked = true
	g.game_orders._cancel_targeting()
	if g.camera_rig != null:
		g.camera_rig.pan_speed *= CAMERA_SLOW
		g.camera_rig.edge_speed *= CAMERA_SLOW
	g.hud.message_label.visible = false
	badge.set_over()
	var w: World = g.world
	var winners: Array = w.victory.winners if w.victory != null else []
	var info := {"result": result, "reason": reason, "time": w.tick / World.TICK_RATE,
		"world": w, "stats": stats, "players": players(), "names": names(), "winners": winners,
		"local": Game.LOCAL_PLAYER, "replay": g.has_method("replay_available") and g.replay_available()}
	var champ: int = winners[0] if not winners.is_empty() else (Game.LOCAL_PLAYER if result == "victory" else -1)
	if champ >= 0:
		info["emblem"] = emblem(champ)
		info["emblem_color"] = Color(FactionsList.FALLBACK_COLORS.get(factions.get(champ, ""), "ffcf5a"))
	g.hud.end_screen.show_end(info)
	g._update_mouse_mode()


## Players that took part (ever had a building), else every slot.
func players() -> Array[int]:
	var w: World = g.world
	var out: Array[int] = []
	for p in w.players.size():
		if w._ever_had_building(p):
			out.append(p)
	if out.is_empty():
		for p in w.players.size():
			out.append(p)
	return out


func names() -> Dictionary:
	var out := {}
	for p in players():
		out[p] = player_name(p)
	return out


func player_name(p: int) -> String:
	var lobby_names := LobbyGame.names(g.lobby) if not g.lobby.is_empty() else [] as Array[String]
	if p < lobby_names.size():
		return lobby_names[p]
	if p == Game.LOCAL_PLAYER:
		return "You"
	return "%s bot" % str(factions.get(p, "Enemy")).capitalize()


## The race emblem: the faction's first start building icon.
func emblem(p: int) -> Texture2D:
	var f = g.world.data.factions.get(factions.get(p, ""))
	if f == null or f.start_buildings.is_empty():
		return null
	return IconLibrary.icon(f.start_buildings[0], "building")


## Back to lobby: the start menu, opened on its Play (lobby) screen.
func _to_lobby() -> void:
	var tree := g.get_tree()
	if tree.has_signal("scene_changed"):
		tree.scene_changed.connect(func() -> void:
			if tree.current_scene != null and tree.current_scene.has_method("open_play"):
				tree.current_scene.open_play(), CONNECT_ONE_SHOT)
	g._back_to_menu()
