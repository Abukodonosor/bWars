## Shares the bot thinking budget across every bot of a match: at most
## PER_TICK bots think on a tick, in round-robin by tick, so 7 bots cost
## about what 2 do. Bot phases run when due (tick >= next run), so a bot that
## sits out a tick catches up on its next turn; the extra delay is at most
## ceil(bots / PER_TICK) - 1 ticks.
##
## The turn order depends only on the tick (never on wall time), so every
## peer of a lockstep match issues the same bot commands.
extends RefCounted

const PER_TICK := 2

var bots: Array = []


func add(bot) -> void:
	if bot != null:
		bots.append(bot)


## Bots whose turn it is on `tick` (all of them when there are few).
func due(tick: int) -> Array:
	var n := bots.size()
	if n <= PER_TICK:
		return bots
	var stride := ceili(float(n) / PER_TICK)
	var out: Array = []
	for i in n:
		if (tick + i) % stride == 0:
			out.append(bots[i])
	return out


func think(tick: int) -> void:
	for b in due(tick):
		b.think()
