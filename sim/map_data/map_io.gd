## MapData layer 1 (extends map_base.gd): reading and checking a map
## dictionary, and writing one back.
extends "map_base.gd"


# --- Reading ---

func _read(d: Dictionary) -> void:
	if int(d.get("format", 0)) != FORMAT:
		errors.append("format must be %d" % FORMAT)
	id = str(d.get("id", ""))
	if not _is_id(id):
		errors.append("id: missing or not snake_case: '%s'" % id)
	name = str(d.get("name", id))
	description = str(d.get("description", ""))
	author = str(d.get("author", ""))
	theme = str(d.get("theme", "meadow"))
	if not _is_id(theme):
		errors.append("theme: not snake_case: '%s'" % theme)
	players = _int_in(d, "players", 1, MAX_PLAYERS, 2)
	width = _int_in(d, "width", MIN_SIZE, MAX_SIZE, MIN_SIZE)
	height = _int_in(d, "height", MIN_SIZE, MAX_SIZE, MIN_SIZE)
	cell_size = _num_pos(d, "cell_size", 2.0)
	height_scale = _num_pos(d, "height_scale", 0.1)
	_read_terrain_types(d.get("terrain_types"))
	_read_terrain(d.get("terrain"))
	_read_heights(d.get("heights"))
	start_locations = _dict_list(d, "start_locations")
	resources = _dict_list(d, "resources")
	buildings = _dict_list(d, "buildings")
	units = _dict_list(d, "units")
	creep_camps = _dict_list(d, "creep_camps")
	doodads = _dict_list(d, "doodads")
	regions = _dict_list(d, "regions")
	expansion_sites = _dict_list(d, "expansion_sites")
	objective_sites = _dict_list(d, "objective_sites")
	frames = _dict_list(d, "frames")
	triggers = _dict_list(d, "triggers")
	var dn: Variant = d.get("day_night", {})
	if dn is Dictionary:
		day_night = (dn as Dictionary).duplicate()
	else:
		errors.append("day_night must be an object")
	_normalise_numbers()
	_check_objects()


func _read_terrain_types(v: Variant) -> void:
	terrain_types = []
	if not v is Array or (v as Array).is_empty():
		errors.append("terrain_types: needs at least one terrain type")
		terrain_types = default_terrain_types()
		return
	if (v as Array).size() > MAX_TERRAIN_TYPES:
		errors.append("terrain_types: at most %d types" % MAX_TERRAIN_TYPES)
	var seen := {}
	for t: Variant in v:
		if not t is Dictionary or not _is_id(str(t.get("id", ""))):
			errors.append("terrain_types: each type needs a snake_case id")
			continue
		var tt: Dictionary = (t as Dictionary).duplicate(true)
		if seen.has(tt["id"]):
			errors.append("terrain_types: duplicate id '%s'" % tt["id"])
		seen[tt["id"]] = true
		terrain_types.append(tt)


func _read_terrain(v: Variant) -> void:
	terrain = PackedByteArray()
	terrain.resize(width * height)
	if not v is Array or (v as Array).size() != height:
		errors.append("terrain: needs %d rows" % height)
		return
	for y in height:
		var row := str(v[y])
		if row.length() != width:
			errors.append("terrain: row %d has %d cells, expected %d" % [y, row.length(), width])
			continue
		for x in width:
			var idx := _B36.find(row[x])
			if idx < 0 or idx >= terrain_types.size():
				errors.append("terrain: row %d col %d: unknown terrain '%s'" % [y, x, row[x]])
				idx = 0
			terrain[y * width + x] = idx


func _read_heights(v: Variant) -> void:
	heights = PackedInt32Array()
	heights.resize((width + 1) * (height + 1))
	if not v is Array or (v as Array).size() != height + 1:
		errors.append("heights: needs %d rows" % (height + 1))
		return
	for y in height + 1:
		var row: Variant = v[y]
		if not row is Array or (row as Array).size() != width + 1:
			errors.append("heights: row %d needs %d values" % [y, width + 1])
			continue
		for x in width + 1:
			var h: Variant = row[x]
			if not (h is int or h is float) or float(h) != floorf(float(h)) \
					or int(h) < MIN_HEIGHT or int(h) > MAX_HEIGHT:
				errors.append("heights: row %d col %d must be an int in %d..%d" % [y, x, MIN_HEIGHT, MAX_HEIGHT])
				continue
			heights[y * (width + 1) + x] = int(h)


func _dict_list(d: Dictionary, key: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var v: Variant = d.get(key, [])
	if not v is Array:
		errors.append("%s: must be a list" % key)
		return out
	for item: Variant in v:
		if item is Dictionary:
			out.append((item as Dictionary).duplicate(true))
		else:
			errors.append("%s: every entry must be an object" % key)
	return out


## JSON gives floats; ids, owners and counts are ints everywhere else.
func _normalise_numbers() -> void:
	const INT_KEYS := ["id", "player", "owner", "amount", "camp", "tunnel_id", "linked_to", "level"]
	for list_name in OBJECT_LISTS + ["start_locations"]:
		for o: Dictionary in get(list_name):
			for k: String in INT_KEYS:
				if o.has(k) and (o[k] is float) and o[k] == floorf(o[k]):
					o[k] = int(o[k])


## Structural checks the sim relies on. Data cross-references (does this unit
## id exist?) are checked by check_against() once the game data is known.
func _check_objects() -> void:
	var seen_ids := {}
	for list_name in OBJECT_LISTS:
		for o: Dictionary in get(list_name):
			var oid: Variant = o.get("id")
			if not oid is int or oid < 1:
				errors.append("%s: every object needs an int id >= 1" % list_name)
				continue
			if seen_ids.has(oid):
				errors.append("%s: duplicate object id %d (also in %s)" % [list_name, oid, seen_ids[oid]])
			seen_ids[oid] = list_name
			if not _has_xy(o):
				errors.append("%s %d: needs numeric x and y" % [list_name, oid])
			elif not contains(Vector2(o["x"], o["y"])):
				errors.append("%s %d: position (%s, %s) is outside the map" % [list_name, oid, o["x"], o["y"]])
	var players_seen := {}
	for s in start_locations:
		var p: Variant = s.get("player")
		if not p is int or p < 0 or p >= players:
			errors.append("start_locations: player must be 0..%d" % (players - 1))
		elif players_seen.has(p):
			errors.append("start_locations: player %d placed twice" % p)
		else:
			players_seen[p] = true
		if not _has_xy(s) or not contains(Vector2(s["x"], s["y"])):
			errors.append("start_locations: player %s needs a position inside the map" % str(p))
	for list_name in ["buildings", "units"]:
		for o: Dictionary in get(list_name):
			var owner: Variant = o.get("owner", NEUTRAL)
			if not owner is int or owner < NEUTRAL or owner >= players:
				errors.append("%s %s: owner must be -1 (neutral) or 0..%d" % [list_name, str(o.get("id")), players - 1])
	var camp_ids := {}
	for c in creep_camps:
		camp_ids[c.get("id")] = true
	for b in buildings:
		if b.has("camp") and (not camp_ids.has(b["camp"]) or int(b.get("owner", NEUTRAL)) != NEUTRAL):
			errors.append("buildings %s: camp %s must exist and the building be neutral" % [str(b.get("id")), str(b["camp"])])
	for u in units:
		if u.has("camp"):
			if not camp_ids.has(u["camp"]):
				errors.append("units %s: camp %s does not exist" % [str(u.get("id")), str(u["camp"])])
			elif int(u.get("owner", NEUTRAL)) != NEUTRAL:
				errors.append("units %s: creeps in a camp must be neutral (owner -1)" % str(u.get("id")))
	_check_tunnels()


## Tunnel entrances (agreed with Agents A and C): buildings sharing a
## "tunnel_id" form one link; each end's "linked_to" names the other end.
func _check_tunnels() -> void:
	var by_tunnel := {}
	var by_id := {}
	for b in buildings:
		by_id[b.get("id")] = b
		if b.has("tunnel_id") or b.has("linked_to"):
			by_tunnel.get_or_add(b.get("tunnel_id"), []).append(b)
	for tid: Variant in by_tunnel:
		var ends: Array = by_tunnel[tid]
		if not tid is int:
			errors.append("buildings: tunnel entrances need an int tunnel_id")
			continue
		if ends.size() != 2:
			errors.append("tunnel %d: needs exactly 2 entrances, has %d" % [tid, ends.size()])
			continue
		for i in 2:
			var a: Dictionary = ends[i]
			var b: Dictionary = ends[1 - i]
			if a.get("linked_to") != b.get("id"):
				errors.append("tunnel %d: entrance %s must have linked_to %s" % [tid, str(a.get("id")), str(b.get("id"))])


func _int_in(d: Dictionary, key: String, lo: int, hi: int, fallback: int) -> int:
	var v: Variant = d.get(key)
	if not (v is int or v is float) or float(v) != floorf(float(v)) or int(v) < lo or int(v) > hi:
		errors.append("%s: must be an int in %d..%d" % [key, lo, hi])
		return fallback
	return int(v)


func _num_pos(d: Dictionary, key: String, fallback: float) -> float:
	if not d.has(key):
		return fallback
	var v: Variant = d[key]
	if not (v is int or v is float) or float(v) <= 0.0:
		errors.append("%s: must be a positive number" % key)
		return fallback
	return float(v)


# --- Writing ---

## Canonical dictionary for saving. Key order is fixed so saved files diff
## cleanly; to_dict(from_dict(d)) == d for any canonical d.
func to_dict() -> Dictionary:
	var rows: Array = []
	for y in height:
		var s := ""
		for x in width:
			s += _B36[terrain[y * width + x]]
		rows.append(s)
	var hrows: Array = []
	for y in height + 1:
		var r: Array = []
		for x in width + 1:
			r.append(heights[y * (width + 1) + x])
		hrows.append(r)
	var d := {"format": FORMAT, "id": id, "name": name}
	if not description.is_empty():
		d["description"] = description
	if not author.is_empty():
		d["author"] = author
	if theme != "meadow":
		d["theme"] = theme
	d["players"] = players
	d["width"] = width
	d["height"] = height
	d["cell_size"] = cell_size
	d["height_scale"] = height_scale
	if not day_night.is_empty():
		d["day_night"] = day_night.duplicate()
	d["terrain_types"] = terrain_types.duplicate(true)
	d["terrain"] = rows
	d["heights"] = hrows
	for key in ["start_locations"] + OBJECT_LISTS + ["frames", "triggers"]:
		if key in OPTIONAL_LISTS and (get(key) as Array).is_empty():
			continue
		d[key] = (get(key) as Array).duplicate(true)
	return d
