## A map: terrain grid, heightmap and everything placed on it.
##
## This is the one loader for maps/*.json, shared by the sim, the client and
## the editor, so a map that saves in the editor always loads in the game.
## The file format is documented in docs/EDITOR.md and schema/map.schema.json.
##
## Coordinates are world units with the origin at the map's top-left corner:
## x grows right (east), y grows down (south). The sim's y is the client's z.
## Floats are fine here: maps are load-time data, and map_setup.gd converts
## positions to fixed-point before they enter the sim.
extends RefCounted

const FORMAT := 1
const MIN_SIZE := 8
const MAX_SIZE := 256
const MAX_TERRAIN_TYPES := 36
const MAX_PLAYERS := 8
const MAX_HEIGHT := 1000
const MIN_HEIGHT := -1000
## Refuse absurd files rather than parsing them (maps are external input).
const MAX_FILE_BYTES := 16 * 1024 * 1024
## Movement layers terrain can allow. Burrowing/digging are unit tags that use
## the terrain's "diggable" flag, not a separate layer (agreed with Agent A).
const LAYERS: Array[String] = ["ground", "air"]
const NEUTRAL := -1
## Placed-object lists that carry a map-unique int "id".
## expansion_sites and objective_sites last: older maps have none, and to_dict leaves the empty lists out.
const OBJECT_LISTS: Array[String] = ["resources", "buildings", "units", "creep_camps", "doodads", "regions", "expansion_sites",
	"objective_sites"]
## Lists to_dict leaves out when empty, so older maps save byte for byte.
const OPTIONAL_LISTS: Array[String] = ["expansion_sites", "objective_sites", "frames"]
const _B36 := "0123456789abcdefghijklmnopqrstuvwxyz"

var id := "untitled"
var name := "Untitled"
var description := ""
var author := ""
## Look of the map (client/scripts/map_theme): "meadow", "cave", "nest", ...
## Visual only; the sim never reads it.
var theme := "meadow"
var players := 2
## Size in cells. The heightmap has (width + 1) x (height + 1) vertices.
var width := 32
var height := 32
## World units per cell.
var cell_size := 2.0
## World units per height step stored in `heights`.
var height_scale := 0.1
## [{id, name, color "#rrggbb", pathing [layers], speed, buildable, diggable}]
var terrain_types: Array[Dictionary] = []
## Cell -> index into terrain_types, row-major (y * width + x).
var terrain := PackedByteArray()
## Vertex heights in steps, row-major (y * (width + 1) + x).
var heights := PackedInt32Array()

var start_locations: Array[Dictionary] = []
var resources: Array[Dictionary] = []
var buildings: Array[Dictionary] = []
var units: Array[Dictionary] = []
var creep_camps: Array[Dictionary] = []
var doodads: Array[Dictionary] = []
var regions: Array[Dictionary] = []
## Base locations: [{id, x, y, radius, layout, richness, player?}] (docs/MAPS.md).
## Colony drop-offs must be built inside one (sim/expansion_sites.gd).
var expansion_sites: Array[Dictionary] = []
## Reserved spots for the later map objective (docs/NEXT_MAP_OBJECTIVE.md): [{id, x, y, kind?}]. Unused yet.
var objective_sites: Array[Dictionary] = []
## Soft ground guides, visual only (client/scripts/terrain_frames): [{type, style?, width?, closed?, name?, points}].
var frames: Array[Dictionary] = []
var triggers: Array[Dictionary] = []
## Clock overrides for this map (fields of data/rules day_night), or {}.
var day_night: Dictionary = {}

## Problems found while loading. A non-empty list means the map must not be used.
var errors: Array[String] = []


static func default_terrain_types() -> Array[Dictionary]:
	return [
		{"id": "ground", "name": "Ground", "color": "#6b8a3a", "pathing": ["ground", "air"], "speed": 1.0, "buildable": true, "diggable": true},
		{"id": "dirt", "name": "Dirt", "color": "#8a6a43", "pathing": ["ground", "air"], "speed": 1.0, "buildable": true, "diggable": true},
		{"id": "leaves", "name": "Leaf litter", "color": "#a8732a", "pathing": ["ground", "air"], "speed": 0.8, "buildable": false, "diggable": true},
		{"id": "moss", "name": "Moss", "color": "#4f7a35", "pathing": ["ground", "air"], "speed": 0.9, "buildable": true, "diggable": true},
		{"id": "sand", "name": "Sand", "color": "#c9b27a", "pathing": ["ground", "air"], "speed": 0.85, "buildable": true, "diggable": true},
		{"id": "rock", "name": "Rock", "color": "#7d7a76", "pathing": ["ground", "air"], "speed": 1.0, "buildable": true, "diggable": false},
		{"id": "water", "name": "Water", "color": "#3f6f9a", "pathing": ["air"], "speed": 1.0, "buildable": false, "diggable": false},
	]


## A blank map filled with the first terrain type at height 0.
static func create(w: int, h: int, map_id: String = "untitled"):
	var m = new()
	m.id = map_id
	m.name = map_id.capitalize()
	m.width = w
	m.height = h
	m.terrain_types = default_terrain_types()
	m.terrain.resize(w * h)
	m.terrain.fill(0)
	m.heights.resize((w + 1) * (h + 1))
	m.heights.fill(0)
	return m


static func load_file(path: String):
	var m = new()
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		m.errors.append("%s: cannot open (%s)" % [path, error_string(FileAccess.get_open_error())])
		return m
	if file.get_length() > MAX_FILE_BYTES:
		m.errors.append("%s: file too large" % path)
		return m
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK:
		m.errors.append("%s:%d: %s" % [path, json.get_error_line(), json.get_error_message()])
		return m
	if not json.data is Dictionary:
		m.errors.append("%s: map must be a JSON object" % path)
		return m
	m._read(json.data)
	for i in m.errors.size():
		m.errors[i] = "%s: %s" % [path.get_file(), m.errors[i]]
	return m


static func from_dict(d: Dictionary):
	var m = new()
	m._read(d)
	return m


func is_valid() -> bool:
	return errors.is_empty()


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


static func _has_xy(o: Dictionary) -> bool:
	return (o.get("x") is float or o.get("x") is int) and (o.get("y") is float or o.get("y") is int)


static func _is_id(s: String) -> bool:
	if s.is_empty() or s.length() > 64:
		return false
	return RegEx.create_from_string("^[a-z][a-z0-9_]*$").search(s) != null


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


## Deep copy, used for undo snapshots.
func duplicate_map():
	var m = get_script().new()
	m.id = id
	m.name = name
	m.description = description
	m.author = author
	m.players = players
	m.width = width
	m.height = height
	m.cell_size = cell_size
	m.height_scale = height_scale
	m.terrain_types = terrain_types.duplicate(true)
	m.terrain = terrain.duplicate()
	m.heights = heights.duplicate()
	m.day_night = day_night.duplicate()
	for key in ["start_locations"] + OBJECT_LISTS + ["frames", "triggers"]:
		m.set(key, (get(key) as Array).duplicate(true))
	return m


# --- Queries ---

func world_size() -> Vector2:
	return Vector2(width * cell_size, height * cell_size)


func contains(p: Vector2) -> bool:
	return p.x >= 0.0 and p.y >= 0.0 and p.x <= width * cell_size and p.y <= height * cell_size


func cell_at(p: Vector2) -> Vector2i:
	return Vector2i(clampi(int(p.x / cell_size), 0, width - 1), clampi(int(p.y / cell_size), 0, height - 1))


func terrain_index(cell: Vector2i) -> int:
	return terrain[cell.y * width + cell.x]


func set_terrain(cell: Vector2i, index: int) -> void:
	terrain[cell.y * width + cell.x] = index


func terrain_type_at(p: Vector2) -> Dictionary:
	return terrain_types[terrain_index(cell_at(p))]


func terrain_type_index(type_id: String) -> int:
	for i in terrain_types.size():
		if terrain_types[i]["id"] == type_id:
			return i
	return -1


func vertex_height(v: Vector2i) -> int:
	return heights[v.y * (width + 1) + v.x]


func set_vertex_height(v: Vector2i, h: int) -> void:
	heights[v.y * (width + 1) + v.x] = clampi(h, MIN_HEIGHT, MAX_HEIGHT)


## Bilinear ground height in world units (rendering and editor picking).
func height_at(p: Vector2) -> float:
	var fx := clampf(p.x / cell_size, 0.0, width)
	var fy := clampf(p.y / cell_size, 0.0, height)
	var x0 := mini(int(fx), width - 1)
	var y0 := mini(int(fy), height - 1)
	var tx := fx - x0
	var ty := fy - y0
	var h00 := vertex_height(Vector2i(x0, y0))
	var h10 := vertex_height(Vector2i(x0 + 1, y0))
	var h01 := vertex_height(Vector2i(x0, y0 + 1))
	var h11 := vertex_height(Vector2i(x0 + 1, y0 + 1))
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), ty) * height_scale


## Whether a unit moving on `layer` ("ground" or "air") may stand at p.
func is_passable(p: Vector2, layer: String) -> bool:
	if not contains(p):
		return false
	if layer == "air":
		return true
	var pathing: Array = terrain_type_at(p).get("pathing", [])
	return pathing.has(layer)


func is_diggable(p: Vector2) -> bool:
	return contains(p) and bool(terrain_type_at(p).get("diggable", false))


func find_object(object_id: int) -> Dictionary:
	for list_name in OBJECT_LISTS:
		for o: Dictionary in get(list_name):
			if o.get("id") == object_id:
				return o
	return {}


func list_of(object_id: int) -> String:
	for list_name in OBJECT_LISTS:
		for o: Dictionary in get(list_name):
			if o.get("id") == object_id:
				return list_name
	return ""


func next_object_id() -> int:
	var top := 0
	for list_name in OBJECT_LISTS:
		for o: Dictionary in get(list_name):
			top = maxi(top, int(o.get("id", 0)))
	return top + 1


## The other end of a tunnel entrance (a building entry), or {} if unlinked.
func tunnel_exit(entrance_id: int) -> Dictionary:
	var e := find_object(entrance_id)
	if e.is_empty() or not e.has("linked_to"):
		return {}
	return find_object(int(e["linked_to"]))


## Checks references into game data, given id sets from whichever loader the
## caller uses: {"units": {id: true}, "buildings": {...}, "factions": {...},
## "tunnel_buildings": {...} (optional), "resources": {...} (optional),
## "air_units": {...} (optional: flyers may sit over water)}.
func check_against(ids: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for u in units:
		if not ids.get("units", {}).has(u.get("unit")):
			out.append("units %s: unknown unit '%s'" % [str(u.get("id")), str(u.get("unit"))])
	for b in buildings:
		if not ids.get("buildings", {}).has(b.get("building")):
			out.append("buildings %s: unknown building '%s'" % [str(b.get("id")), str(b.get("building"))])
		elif b.has("tunnel_id") and ids.has("tunnel_buildings") \
				and not ids["tunnel_buildings"].has(b.get("building")):
			out.append("buildings %s: '%s' is not a tunnel entrance (no tunnel object)" % [str(b.get("id")), b.get("building")])
	for s in start_locations:
		if s.has("faction") and not ids.get("factions", {}).has(s["faction"]):
			out.append("start_locations: unknown faction '%s'" % str(s["faction"]))
	# Ground objects on terrain ground units cannot cross (e.g. creeps in a
	# river) would be stuck there forever.
	for list_name in ["units", "buildings", "resources", "creep_camps", "start_locations"]:
		for o: Dictionary in get(list_name):
			if not _has_xy(o) or not contains(Vector2(o["x"], o["y"])):
				continue
			if list_name == "units" and ids.get("air_units", {}).has(o.get("unit")):
				continue
			if not is_passable(Vector2(o["x"], o["y"]), "ground"):
				var label := "player %s start" % str(o.get("player")) if list_name == "start_locations" else "%s %s" % [list_name, str(o.get("id"))]
				out.append("%s: on %s, which ground units cannot cross" % [label, terrain_type_at(Vector2(o["x"], o["y"]))["id"]])
	if ids.has("resources"):
		for r in resources:
			if not ids["resources"].has(r.get("resource")):
				out.append("resources %s: unknown resource '%s'" % [str(r.get("id")), str(r.get("resource"))])
	return out
