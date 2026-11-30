## MapData layer 0 (base of the chain ending in sim/map_data.gd): format
## constants, the map's fields, default terrain and the queries.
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


static func _has_xy(o: Dictionary) -> bool:
	return (o.get("x") is float or o.get("x") is int) and (o.get("y") is float or o.get("y") is int)


static func _is_id(s: String) -> bool:
	if s.is_empty() or s.length() > 64:
		return false
	return RegEx.create_from_string("^[a-z][a-z0-9_]*$").search(s) != null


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
