## Per-minute income for the top bar: resources the player's workers
## deposited over the last minute of game time (scaled up while the match is
## younger than that), plus the flat income of finished buildings. Fed from
## the sim's "deposited" events; cheap (a short list per player).
extends RefCounted

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const GameData = preload("res://sim/game_data.gd")

const WINDOW_TICKS := 60 * World.TICK_RATE
## Below this much history the estimate is too jumpy to show.
const MIN_TICKS := 10 * World.TICK_RATE

## [tick, resource, amount], oldest first.
var _deposits: Array = []


func record(tick: int, resource: String, amount: int) -> void:
	_deposits.append([tick, resource, amount])


## resource -> amount per minute (int), or {} until there is enough history.
func per_minute(world: World, player: int) -> Dictionary:
	var now: int = world.tick
	while not _deposits.is_empty() and _deposits[0][0] <= now - WINDOW_TICKS:
		_deposits.pop_front()
	var out := {}
	if now >= MIN_TICKS:
		var span := float(mini(now, WINDOW_TICKS))
		for d: Array in _deposits:
			out[d[1]] = out.get(d[1], 0.0) + d[2] * WINDOW_TICKS / span
	for e in world.entities():
		if e.kind == Entity.Kind.BUILDING and e.owner == player and not e.constructing:
			var income: Dictionary = world.data.buildings[e.type_id].income
			for r: String in income:
				out[r] = out.get(r, 0.0) + income[r]
	for r: String in out:
		out[r] = roundi(out[r])
	return out
