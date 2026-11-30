## Vision layer 1 (extends vision_base.gd): visibility queries and the
## spotted / lost events and ghost buildings.
extends "vision_base.gd"


# --- Queries ---

## Cell index of a fixed-point position, or -1 off the grid.
func cell_index(p: Vector2i) -> int:
	var lx := p.x - origin.x
	var ly := p.y - origin.y
	if lx < 0 or ly < 0:
		return -1
	var cx := lx / cell
	var cy := ly / cell
	if cx >= w or cy >= h:
		return -1
	return cy * w + cx


func _slot_of(player: int) -> int:
	return clampi(player + 1, 0, _view_slots.size() - 1)


## Whether `player` sees the ground at fixed-point `pos`.
func is_visible(player: int, pos: Vector2i) -> bool:
	if not enabled or reveal_map:
		return true
	return _cell_visible(_slot_of(player), cell_index(pos), false)


func _cell_visible(slot: int, c: int, air: bool) -> bool:
	if c < 0:
		return false
	if air and not levels.is_empty():
		for s in _view_slots[slot]:
			if _air[s * _n + c] > 0:
				return true
		return false
	for s in _view_slots[slot]:
		if _vis[s * _n + c] > 0:
			return true
	return false


func _cell_detected(slot: int, c: int) -> bool:
	if c < 0:
		return false
	for s in _view_slots[slot]:
		if _det[s * _n + c] > 0:
			return true
	return false


## UNEXPLORED, EXPLORED or VISIBLE for a cell (Vector2i cell coordinates).
func visibility(player: int, c: Vector2i) -> int:
	if not enabled or reveal_map:
		return VISIBLE
	if c.x < 0 or c.y < 0 or c.x >= w or c.y >= h:
		return UNEXPLORED
	var slot := _slot_of(player)
	var i := c.y * w + c.x
	if _cell_visible(slot, i, false):
		return VISIBLE
	for s in _view_slots[slot]:
		if _explored[s * _n + i] == 1:
			return EXPLORED
	return UNEXPLORED


## Whether `player` can see entity `e` (and so target it).
func can_see(player: int, e: Entity) -> bool:
	if not enabled:
		return true
	if e == null or not e.alive:
		return false
	var slot := _slot_of(player)
	var vs := _view_slots[slot]
	var own_slot := e.owner + 1
	for s in vs:
		if s == own_slot:
			return true
	if e.hidden:
		return false
	var c := cell_index(e.position)
	var seen := reveal_map or _cell_visible(slot, c, e.air)
	if not seen and e.kind == Entity.Kind.BUILDING:
		# Big buildings show as soon as any corner of the footprint is in sight.
		var he := e.half_extents
		for corner: Vector2i in [Vector2i(-he.x, -he.y), Vector2i(he.x, -he.y), Vector2i(-he.x, he.y), Vector2i(he.x, he.y)]:
			if _cell_visible(slot, cell_index(e.position + corner), false):
				seen = true
				break
	if not seen:
		return false
	if stealthed(e) and not revealed(e) and not _cell_detected(slot, c):
		return false
	return true


## Fixed snapshot of visibility for the client: one byte per cell
## (UNEXPLORED / EXPLORED / VISIBLE), row-major w x h.
func grid_bytes(player: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(w * h)
	if not enabled or reveal_map:
		out.fill(VISIBLE)
		return out
	var vs := _view_slots[_slot_of(player)]
	for s in vs:
		var base := s * _n
		for i in _n:
			if _vis[base + i] > 0:
				out[i] = VISIBLE
			elif _explored[base + i] == 1 and out[i] == UNEXPLORED:
				out[i] = EXPLORED
	return out


## Building id -> last known state ({type_id, owner, position, hp,
## constructing}) of enemy buildings that `player` saw and that are now in fog.
func ghosts(player: int) -> Dictionary:
	if player < 0 or player >= _ghosts.size():
		return {}
	return _ghosts[player]


func explored_cells(player: int) -> int:
	if not enabled:
		return w * h
	var slot := _slot_of(player)
	var best := 0
	for s in _view_slots[slot]:
		best = maxi(best, _explored_count[s])
	return best


# --- Events and ghosts ---

func _event_pass(all: bool) -> void:
	var n: int = world.players.size()
	if n == 0:
		return
	var slice: int = world.tick % EVENT_INTERVAL
	for e: Entity in world._entities:
		if not e.alive or e.kind == Entity.Kind.RESOURCE:
			continue
		if not all and e.id % EVENT_INTERVAL != slice:
			continue
		var mask := 0
		if reveal_map or e.kind == Entity.Kind.BUILDING or e.hidden:
			for p in n:
				if (e.owner < 0 or not allied(p, e.owner)) and can_see(p, e):
					mask |= 1 << p
		else:
			# Inlined can_see for units: one cell lookup, then per player.
			var c := cell_index(e.position)
			var grid := _air if e.air and not levels.is_empty() else _vis
			var hide := stealthed(e) and not revealed(e)
			if c >= 0:
				for p in n:
					if e.owner >= 0 and allied(p, e.owner):
						continue
					var vs: PackedInt32Array = _view_slots[p + 1]
					var seen := false
					for s in vs:
						if grid[s * _n + c] > 0:
							seen = true
							break
					if seen and hide:
						seen = false
						for s in vs:
							if _det[s * _n + c] > 0:
								seen = true
								break
					if seen:
						mask |= 1 << p
		var old := e.vision_seen
		if mask == old:
			continue
		e.vision_seen = mask
		for p in n:
			var bit := 1 << p
			if mask & bit and not old & bit:
				var first: bool = not _ever_seen[p].has(e.id)
				_ever_seen[p][e.id] = true
				_ghosts[p].erase(e.id)
				world._event("unit_spotted", {"player": p, "id": e.id, "owner": e.owner, "kind": e.kind,
					"type_id": e.type_id, "x": e.position.x, "y": e.position.y, "first": first})
			elif old & bit and not mask & bit:
				if e.kind == Entity.Kind.BUILDING:
					_ghosts[p][e.id] = {"type_id": e.type_id, "owner": e.owner, "position": e.position,
						"hp": e.hp, "constructing": e.constructing}
				world._event("unit_lost", {"player": p, "id": e.id, "owner": e.owner})
	if not all and slice != 0:
		return
	# A ghost goes away once its spot is seen again and the building is gone.
	for p in n:
		var g: Dictionary = _ghosts[p]
		if g.is_empty():
			continue
		for id: int in g.keys():
			var b: Entity = world._by_id.get(id)
			if b != null and b.alive:
				continue
			if is_visible(p, g[id]["position"]):
				g.erase(id)
