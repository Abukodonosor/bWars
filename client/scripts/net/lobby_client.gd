## The client side of a lobby: mirrors the host's settings and forwards this
## seat's edits. With LocalHost the client and host are the same process;
## a LAN client would receive settings over the wire and send requests.
extends RefCounted

signal settings_received(settings: RefCounted)

var host: RefCounted
## The slot this client controls (1-based; the local human).
var seat := 1


func connect_to(lobby_host: RefCounted) -> void:
	host = lobby_host
	host.settings_changed.connect(func(s: RefCounted) -> void: settings_received.emit(s))


func send(new_settings: RefCounted) -> bool:
	return host != null and host.request_change(seat, new_settings)
