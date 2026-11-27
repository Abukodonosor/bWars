## Lobby host for single-machine play: every slot is local, nothing goes on
## the network, and start() hands the settings to the MatchLauncher like the
## classic match setup does. The lobby screen talks only to the LobbyHost /
## LobbyClient API, so a LanHost can replace this without UI changes.
extends "res://scripts/net/lobby_host.gd"

const Launcher = preload("res://scripts/match_launcher.gd")

## The menu's loaded modes (MatchSettings.to_args needs them).
var modes: Array = []


func start() -> void:
	Launcher.set_settings(settings, modes)
	match_starting.emit(settings)
