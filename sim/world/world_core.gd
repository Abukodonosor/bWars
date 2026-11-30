## World layer 2 (extends world_state.gd): alliance, terrain cell and entity
## lookups, events, payment and the entry points into the parts in sim/world/
## that lower layers call.
extends "world_state.gd"


## Same player or same team (World.teams, set by vision.set_teams). Allies
## never fight, shove each other like their own units and share victory.
## Neutral creeps (-1) have no allies.
func allied(a: int, b: int) -> bool:
	return vision.allied(a, b)


## The one hostility rule (sim validator, combat, client picker, bot): another
## team's player, or a neutral creep vs a player. Own and allied (lobby
## team) units and buildings are never hostile.
func is_hostile(a: int, b: int) -> bool:
	return not allied(a, b)


## Player -> team id for alliances and shared vision (lobby teams).
func set_teams(team_of: Array) -> void:
	vision.set_teams(team_of)


func ground_passable(p: Vector2i) -> bool:
	return _cell_flag(_passable, p)


func diggable(p: Vector2i) -> bool:
	return _cell_flag(_diggable, p)


## `p` moved inside map_bounds (inclusive start, exclusive end).
func clamp_to_map(p: Vector2i) -> Vector2i:
	return Vector2i(clampi(p.x, map_bounds.position.x, map_bounds.end.x - 1),
		clampi(p.y, map_bounds.position.y, map_bounds.end.y - 1))


func _cell_flag(grid: PackedByteArray, p: Vector2i) -> bool:
	if grid.is_empty():
		return true
	if p.x < 0 or p.y < 0:
		return false
	var cx := p.x / _cell
	var cy := p.y / _cell
	if cx >= _grid_w or cy >= _grid_h:
		return false
	return grid[cy * _grid_w + cx] == 1


# --- Queries ---

func get_entity(id: int) -> Entity:
	var e: Entity = _by_id.get(id)
	return e if e != null and e.alive else null


## Live entities in id order. Treat as read-only.
func entities() -> Array[Entity]:
	return _entities


## Projectiles in flight, in id order (their own id sequence). Treat as
## read-only. Not part of entities(): they cannot be selected or targeted.
func projectiles() -> Array[Projectile]:
	return combat.projectiles()


func _event(type: String, fields: Dictionary = {}) -> void:
	var ev := {"type": type, "tick": tick}
	ev.merge(fields)
	events.append(ev)


func _reject(cmd: Command, reason: String) -> void:
	_event("rejected", {"command": cmd.describe(), "reason": reason, "player": cmd.player})


func _reject_unit(u: Entity, reason: String) -> void:
	_event("rejected", {"command": "unit %d" % u.id, "reason": reason, "player": u.owner})


static func _rect_dist(c: Vector2i, half: Vector2i, p: Vector2i) -> int:
	var dx := maxi(absi(p.x - c.x) - half.x, 0)
	var dy := maxi(absi(p.y - c.y) - half.y, 0)
	return Fixed.isqrt(dx * dx + dy * dy)

# --- Tunnels ---

## Where a finished unit appears: the building's front edge, spread sideways
## by the seeded RNG so a batch does not stack on one spot.


func _can_afford(player: int, cost: Dictionary) -> bool:
	for k: String in cost:
		if players[player].get(k, 0) < cost[k]:
			return false
	return true


func _pay(player: int, cost: Dictionary) -> void:
	for k: String in cost:
		players[player][k] = players[player].get(k, 0) - cost[k]


# --- Moved to sim/world/ (entry points other code calls) ---

func _clear_order(u: Entity) -> void: world_orders._clear_order(u)

func _commandable_units(cmd: Command) -> Array[Entity]: return world_commands._commandable_units(cmd)

func _enemy_near(u: Entity, r: int) -> bool: return world_units._enemy_near(u, r)

func _is_entrance(e: Entity) -> bool: return world_tunnels._is_entrance(e)

func _point_open(p: Vector2i, r: int) -> bool: return world_spots._point_open(p, r)


## A unit gave up reaching `goal`: counted, remembered and sent as an event
## (path_failed) for the path overlay and the log.
func _path_failed(u: Entity, reason: String, goal: Vector2i) -> void:
	path_failed_count += 1
	last_path_fail[u.id] = reason
	_event("path_failed", {"id": u.id, "player": u.owner, "reason": reason, "pos": u.position, "goal": goal})
