## Populates a World from a MapData: start bases, resource nodes, pre-placed
## buildings and units, and neutral creeps.
##
## Kept apart from world.gd so the map format can evolve without touching the
## sim core. Spawning goes through World's public spawn_* API in a fixed order
## (starts by player, then each list in file order), so the same map always
## yields the same entity ids and the same state hash.
extends RefCounted

const Fixed = preload("fixed.gd")
const MapData = preload("map_data.gd")
const TerrainGrid = preload("terrain_grid.gd")

## Faction start blocks are laid out around the start location: buildings in
## a row, units in a line in front of them (world units).
const START_UNIT_ROW := 4.0
const START_SPACING := 1.5


## faction_by_player: player index -> faction id, used for start locations
## that do not fix a faction. faction_starts: faction id -> the "start" object
## of that faction's data file ({resources, buildings, units}).
## Returns {"entity_ids": {map object id: sim entity id}, "errors": [...]}.
## Unknown ids are reported and skipped rather than asserted, because maps are
## user content and a stale map should not crash a match.
## The World's match options (World.set_rules, called first) scale the start
## resources and can keep the clock off.
static func populate(world, map: MapData, faction_by_player: Dictionary, faction_starts: Dictionary) -> Dictionary:
	# Water/cliff pathing and diggability first, so every match built from a
	# map (client, editor playtest, headless AI runs) plays by the same rules.
	TerrainGrid.apply(world, map)
	world.expansion.load_from(map)
	# Per-map clock: each field overrides the rules file. A match whose
	# options turn the clock off keeps it off.
	if not map.day_night.is_empty() and world.rules.day_night:
		var clock: Dictionary = world.data.day_night.duplicate()
		clock.merge(map.day_night, true)
		world.configure_day_night(clock)
	var ids := {}
	var errors: Array[String] = []
	var starts := map.start_locations.duplicate()
	starts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["player"]) < int(b["player"]))
	for s: Dictionary in starts:
		var player := int(s["player"])
		if player >= world.players.size():
			continue
		var faction := str(s.get("faction", faction_by_player.get(player, "")))
		if not faction_starts.has(faction):
			errors.append("start %d: no start data for faction '%s'" % [player, faction])
			continue
		_spawn_start(world, player, world.rules.start_block(faction_starts[faction]), Vector2(s["x"], s["y"]), map, errors)
	for r in map.resources:
		var e = world.spawn_resource(str(r["resource"]), int(r["amount"]), to_fixed(r),
				Fixed.from_float(float(r.get("radius", 1.0))))
		ids[r["id"]] = e.id
	world.neutral.set_map_size(map.world_size())
	# Camps first, so structures and creeps join their camp as they spawn.
	for c in map.creep_camps:
		world.neutral.add_camp(c)
	for b in map.buildings:
		var owner := int(b.get("owner", MapData.NEUTRAL))
		if not world.data.buildings.has(b["building"]):
			errors.append("building %d: unknown building '%s'" % [b["id"], b["building"]])
		elif owner >= world.players.size():
			errors.append("building %d: owner %d has no player slot" % [b["id"], owner])
		else:
			var be = world.spawn_building(b["building"], owner, to_fixed(b))
			ids[b["id"]] = be.id
			if owner == MapData.NEUTRAL and b.has("camp"):
				world.neutral.add_structure(be, int(b["camp"]))
	for u in map.units:
		var owner := int(u.get("owner", MapData.NEUTRAL))
		if not world.data.units.has(u["unit"]):
			errors.append("unit %d: unknown unit '%s'" % [u["id"], u["unit"]])
		elif owner >= world.players.size():
			errors.append("unit %d: owner %d has no player slot" % [u["id"], owner])
		else:
			var e = world.spawn_unit(u["unit"], owner, to_fixed(u))
			ids[u["id"]] = e.id
			var camp := int(u.get("camp", -1)) if owner == MapData.NEUTRAL else -1
			if camp >= 0:
				world.neutral.add_creep(e, camp)
	return {"entity_ids": ids, "errors": errors}


static func _toward_centre(map: MapData, origin: Vector2) -> Vector2:
	var toward := (map.world_size() / 2.0 - origin).normalized()
	return toward if toward != Vector2.ZERO else Vector2.DOWN


static func _spawn_start(world, player: int, start: Dictionary, origin: Vector2, map: MapData, errors: Array[String]) -> void:
	world.add_resources(player, start.get("resources", {}))
	# Buildings go in a row centred on the start location, facing the map centre
	# so units spill toward the action rather than into the map edge.
	var toward := _toward_centre(map, origin)
	var side := Vector2(-toward.y, toward.x)
	var bids: Array = start.get("buildings", [])
	var x := -(bids.size() - 1) * 2.5
	for bid: Variant in bids:
		if world.data.buildings.has(bid):
			world.spawn_building(bid, player, _fp(origin + side * x))
		else:
			errors.append("start %d: unknown building '%s'" % [player, bid])
		x += 5.0
	var n := 0
	for entry: Dictionary in start.get("units", []):
		n += int(entry.get("count", 1))
	var i := 0
	for entry: Dictionary in start.get("units", []):
		var uid := str(entry.get("id", ""))
		if not world.data.units.has(uid):
			errors.append("start %d: unknown unit '%s'" % [player, uid])
			continue
		for k in int(entry.get("count", 1)):
			var off := side * ((i - (n - 1) / 2.0) * START_SPACING) + toward * START_UNIT_ROW
			world.spawn_unit(uid, player, _fp(origin + off))
			i += 1


## Reads every faction's "start" block from data/factions/*.json.
## (The sim's DataLoader does not load factions on every branch yet.)
static func read_faction_starts(data_dir: String) -> Dictionary:
	var out := {}
	var dir := data_dir.path_join("factions")
	for f in DirAccess.get_files_at(dir):
		if f.get_extension() != "json":
			continue
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join(f)))
		if d is Dictionary and d.has("id"):
			out[d["id"]] = d.get("start", {})
	return out


static func to_fixed(o: Dictionary) -> Vector2i:
	return Vector2i(Fixed.from_float(float(o["x"])), Fixed.from_float(float(o["y"])))


static func _fp(v: Vector2) -> Vector2i:
	return Vector2i(Fixed.from_float(v.x), Fixed.from_float(v.y))
