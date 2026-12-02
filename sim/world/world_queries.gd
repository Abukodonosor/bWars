## World layer 3 (extends world_core.gd): read-only queries (supply,
## mutations, species, research, placement and tech requirements) and loot.
extends "world_core.gd"


## Puts one pickup (data/loot id) on the ground at `pos` (map items,
## triggers). Returns its id in loot.pickups(), or -1 for an unknown id.
## Nothing spawns when the match rules turn loot off (Classic, docs/OPTIONS.md).
func spawn_pickup(pickup_id: String, pos: Vector2i, source: String = "map") -> int:
	return loot.spawn(pickup_id, pos, source) if rules.loot else -1


## Rolls a loot table at `pos`: a table id or a matcher such as "camp:hard"
## (cleared creep camps) or "cache:small" (map caches). Returns pickup ids.
func drop_loot(table_or_matcher: String, pos: Vector2i, source: String = "") -> Array[int]:
	return loot.drop(table_or_matcher, pos, source) if rules.loot else ([] as Array[int])


func add_resources(player: int, amounts: Dictionary) -> void:
	for k: String in amounts:
		players[player][k] = players[player].get(k, 0) + int(amounts[k])


func count_units(owner: int, type_id: String) -> int:
	var n := 0
	for e in _entities:
		if e.alive and e.kind == Entity.Kind.UNIT and e.owner == owner and e.type_id == type_id:
			n += 1
	return n


## Supply in use: units (a mutating worker already counts as its target),
## plus units queued in production (reserved when queued, as in SC2).
func supply_used(player: int) -> int:
	var total := 0
	for e in _entities:
		if not e.alive or e.owner != player:
			continue
		if e.kind == Entity.Kind.UNIT:
			if e.mutating:
				total += mutation_rules.supply_of(e)
			else:
				total += data.units[e.type_id].supply
		elif e.kind == Entity.Kind.BUILDING:
			for u in e.production:
				total += data.units[u].supply
	return total


## Supply cap from a player's finished buildings, clamped to max_supply.
func supply_cap(player: int) -> int:
	var total := 0
	for e in _entities:
		if e.alive and e.kind == Entity.Kind.BUILDING and e.owner == player and not e.constructing:
			total += data.buildings[e.type_id].supply
	return mini(total, max_supply)


func has_supply_for(player: int, extra: int) -> bool:
	return extra <= 0 or supply_used(player) + extra <= supply_cap(player)


## Mutations running inside a building, oldest first:
## [{"unit_id", "mutation_id", "to_unit", "elapsed", "total"}] in ticks.
func mutations_in(building_id: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e in _entities:
		if e.alive and e.mutating and e.target_id == building_id:
			var m: GameData.MutationDef = data.any_mutation(e.mutation_id)
			out.append({"unit_id": e.id, "mutation_id": m.id, "to_unit": e.mutation_to,
				"elapsed": m.ticks - e.timer, "total": m.ticks})
	return out


## Units queued at a building's door for a free mutation slot, first first.
func mutation_queue(building_id: int) -> Array[int]:
	var b := get_entity(building_id)
	return b.mutation_waiting.duplicate() if b != null else ([] as Array[int])


## A mutating unit's progress 0..1 (for its bar), or -1 when not inside.
func mutation_progress(unit_id: int) -> float:
	var u := get_entity(unit_id)
	if u == null or not u.mutating:
		return -1.0
	var m: GameData.MutationDef = data.any_mutation(u.mutation_id)
	return float(m.ticks - u.timer) / float(maxi(1, m.ticks))


func species_of(player: int) -> String:
	return species[player] if player >= 0 and player < species.size() else ""


func set_species(player: int, species_id: String) -> void:
	if player >= 0 and player < species.size():
		species[player] = species_id


func research_of(player: int) -> Array:
	return research[player] if player >= 0 and player < research.size() else []


## Marks a research done (a research system calls this; tests too).
func complete_research(player: int, research_id: String) -> void:
	if player >= 0 and player < research.size() and not research[player].has(research_id):
		research[player].append(research_id)
		research[player].sort()


## "night" in the clock's full-dark phase, else "day" (dusk and dawn count
## as day): what a mutation's time_of_day compares against.
func time_of_day() -> String:
	return "night" if day_night.is_night() else "day"


## Data tags plus tags granted by evolution traits (Tunnel Network: burrow).
func unit_has_tag(e: Entity, tag: String) -> bool:
	if (data.units[e.type_id] as GameData.UnitDef).has_tag(tag):
		return true
	return e.evolution != null and evolution.bonus_of(e).tags.has(tag)


## Why `type_id` cannot be placed at `pos`, or "" if it can. Units do not
## block placement (they get out of the way, as in SC2).
## `player` >= 0 also applies the race rules (sim/placement_rules.gd).
func placement_error(type_id: String, pos: Vector2i, player: int = -1) -> String:
	var def: GameData.BuildingDef = data.buildings.get(type_id)
	if def == null:
		return "unknown building"
	# Higher mound levels only regrow on the level before; a tier 1 level
	# (the Mound Cathedral) may also be built fresh.
	if not def.upgrades_from.is_empty() and (def.tier > 1 or PlacementRules.upgrade_base(self, player, def, pos) != null):
		return PlacementRules.upgrade_error(self, player, def, pos)
	var h := def.half_extents
	if pos.x - h.x < map_bounds.position.x or pos.y - h.y < map_bounds.position.y \
			or pos.x + h.x > map_bounds.end.x or pos.y + h.y > map_bounds.end.y:
		return "outside the map"
	# Centre, edge midpoints and (just inside) corners must be walkable ground.
	for off: Vector2i in [Vector2i.ZERO, Vector2i(h.x, 0), Vector2i(-h.x, 0), Vector2i(0, h.y), Vector2i(0, -h.y),
			Vector2i(h.x - 1, h.y - 1), Vector2i(1 - h.x, h.y - 1), Vector2i(h.x - 1, 1 - h.y), Vector2i(1 - h.x, 1 - h.y)]:
		if not ground_passable(pos + off):
			return "can't build on water or cliffs"
	if def.is_tunnel() and not diggable(pos):
		return "ground here can't be dug"
	var site_err := expansion.placement_error(def, pos)
	if not site_err.is_empty():
		return site_err
	for e in _entities:
		if not e.alive:
			continue
		if e.kind == Entity.Kind.BUILDING and absi(pos.x - e.position.x) < h.x + e.half_extents.x \
				and absi(pos.y - e.position.y) < h.y + e.half_extents.y:
			return "overlaps a building"
		if e.kind == Entity.Kind.RESOURCE and _rect_dist(pos, h, e.position) < e.radius + RESOURCE_CLEARANCE:
			return "too close to resources"
	return PlacementRules.error(self, player, def, pos) if player >= 0 else ""


## Building ids from `requires` the player does not own finished, in data order.
func missing_requirements(player: int, building_type: String) -> Array[String]:
	var missing: Array[String] = []
	var def: GameData.BuildingDef = data.buildings[building_type]
	for req in def.requires:
		if not _has_finished_building(player, req):
			missing.append(req)
	_need_base_tier(player, def.requires_base_tier, missing)
	return missing


## Main base tier of `player`: the highest base_tier among their finished
## bases (1 when none says more).
func base_tier(player: int) -> int:
	var best := 1
	for e in _entities:
		if e.alive and e.owner == player and e.kind == Entity.Kind.BUILDING and not e.constructing:
			best = maxi(best, (data.buildings[e.type_id] as GameData.BuildingDef).base_tier)
	return best


## The building that raises `player`'s base to `tier`: the upgrade of their
## own base, else their faction's base of that tier; "" when there is none.
func base_upgrade_type(player: int, tier: int) -> String:
	for e in _entities:
		if e.alive and e.owner == player and e.kind == Entity.Kind.BUILDING:
			var d: GameData.BuildingDef = data.buildings[e.type_id]
			if d.base_tier > 0 and not d.upgrades_to.is_empty() and data.buildings[d.upgrades_to].base_tier == tier:
				return d.upgrades_to
	return ""


## How a missing requirement reads: "Base T2 (Queen's Great Mound)" for a
## base tier gate, else the building's name.
func requirement_name(building_type: String) -> String:
	var d: GameData.BuildingDef = data.buildings[building_type]
	return "Base T%d (%s)" % [d.base_tier, d.name] if d.base_tier >= 2 else d.name


## A base tier gate shows up as the building that raises the base (the bot
## builds it, the UI names it "Base T2").
func _need_base_tier(player: int, need: int, missing: Array[String]) -> void:
	if need <= 1 or base_tier(player) >= need:
		return
	var up := base_upgrade_type(player, need)
	if not up.is_empty() and not missing.has(up):
		missing.append(up)


## Building ids a mutation `requires` that the player does not own finished
## (tier gates such as the Beetle Pen for T3 mutations).
func mutation_missing(player: int, m: GameData.MutationDef) -> Array[String]:
	var missing: Array[String] = []
	for req in m.requires:
		if data.buildings.has(req) and not _has_finished_building(player, req):
			missing.append(req)
	_need_base_tier(player, m.requires_base_tier, missing)
	return missing


## True when `player` owns `type_id` finished, or a later level of it (a
## base upgraded in place, or regrowing, still counts as the base it grew from).
func _has_finished_building(player: int, type_id: String) -> bool:
	for e in _entities:
		if not e.alive or e.kind != Entity.Kind.BUILDING or e.owner != player:
			continue
		var d: GameData.BuildingDef = data.buildings[e.type_id]
		if e.constructing:
			# A base regrowing in place still is the level it grows from.
			if e.upgrade_hp > 0 and not d.upgrades_from.is_empty():
				d = data.buildings[d.upgrades_from]
			else:
				continue
		if d.id == type_id:
			return true
		while not d.upgrades_from.is_empty():
			if d.upgrades_from == type_id:
				return true
			d = data.buildings[d.upgrades_from]
	return false
