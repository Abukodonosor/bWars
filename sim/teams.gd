## Team helpers over World.teams (player -> team id, set from the lobby via
## World.set_teams). A player missing from the list is alone on its team.
## Pure functions of the World state, so replays and lockstep stay exact.
extends RefCounted


static func team(world, p: int) -> int:
	var t: Array = world.teams
	return int(t[p]) if p >= 0 and p < t.size() else 1000 + p


## Distinct teams among players `ps`, sorted.
static func ids(world, ps: Array[int]) -> Array[int]:
	var out: Array[int] = []
	for p in ps:
		var t := team(world, p)
		if not out.has(t):
			out.append(t)
	out.sort()
	return out


## Players in `pool` whose team is one of `team_ids` (a shared victory).
static func members(world, team_ids: Array[int], pool: Array[int]) -> Array[int]:
	var out: Array[int] = []
	for p in pool:
		if team_ids.has(team(world, p)):
			out.append(p)
	return out


## Every player not allied with `p` (the bot's enemy list).
static func enemies_of(world, p: int) -> Array[int]:
	var out: Array[int] = []
	for q in world.players.size():
		if not world.allied(p, q):
			out.append(q)
	return out
