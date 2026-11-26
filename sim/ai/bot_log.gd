## Bot debug log: why the bot does what it does. Off by default; enable with
## the bot option "log": true (client: --bot-log or settings.cfg [bot] log).
## Records every decision (last_action changes), every command sent, every
## rejected command, watchdog actions and a heartbeat every HEARTBEAT ticks
## (bank, supply, workers, army, state), so an idle bot shows why.
## Engine-free: lines stay in memory (a ring of MAX_LINES); the client
## decides where they go (dump() / take_new()).
extends RefCounted

const MAX_LINES := 4000
const HEARTBEAT := 200

var enabled := false
var lines: Array[String] = []
var _new_from := 0
var _dropped := 0


func add(tick: int, kind: String, text: String) -> void:
	if not enabled:
		return
	lines.append("%6d %d:%02d [%s] %s" % [tick, tick / 1200, tick / 20 % 60, kind, text])
	if lines.size() > MAX_LINES:
		var cut := lines.size() - MAX_LINES
		lines = lines.slice(cut)
		_dropped += cut
		_new_from = maxi(0, _new_from - cut)


## Lines added since the last call (for appending to a file).
func take_new() -> Array[String]:
	var out: Array[String] = lines.slice(_new_from)
	_new_from = lines.size()
	return out


func dump() -> String:
	var head := "(%d older lines dropped)\n" % _dropped if _dropped > 0 else ""
	return head + "\n".join(lines)
