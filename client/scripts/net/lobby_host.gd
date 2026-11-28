## The host side of a lobby: owns the authoritative MatchSettings, accepts
## slot changes from clients and starts the match. Only LocalHost exists
## today; a LAN host would subclass this, send `settings_changed` to peers
## and wait for every peer's ready before `start`. See docs/LOBBY.md.
extends RefCounted

signal settings_changed(settings: RefCounted)
signal match_starting(settings: RefCounted)

var settings: RefCounted


## Applies a change requested by a seat (`seat`: the slot number asking).
## Hosts may refuse (return false), e.g. a client editing another's slot.
func request_change(_seat: int, new_settings: RefCounted) -> bool:
	settings = new_settings
	settings_changed.emit(settings)
	return true


## Seats a remote player could take (Open slots). Local host: none join.
func open_seats() -> Array[int]:
	return []


## Starts the match for every peer with the same settings (and seed).
func start() -> void:
	match_starting.emit(settings)
