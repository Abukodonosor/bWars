## Fog of war: what each player can see. Deterministic, integer only.
##
## The map is split into vision cells (one map cell, i.e. 2x2 nav cells by
## default). Every vision source (unit or building) stamps a circle into its
## owner's count grid: +1 for each cell it sees. A cell is visible to a player
## while the count is above zero for that player or a vision-sharing ally.
## Sources only re-stamp when their cell, radius, height level or layer
## changes, so an idle army costs one cheap comparison per unit per tick.
##
## Rules (docs/FOG.md):
## - Explored cells (seen at least once) stay remembered; the client greys them.
## - High ground: a ground source sees cells whose height level is at most its
##   own, plus the 3x3 cells around it. Flyers see every cell in range.
## - Flyers are seen from any cell in range regardless of height (a second
##   grid with no height mask, kept only when the map has heights).
## - Burrowed or stealthed units are hidden from enemies unless a detector
##   covers them (detection radius on units and buildings) or they carry a
##   "reveal" buff (abilities.gd reveal effect).
## - Enemies that are not visible cannot be acquired or targeted (combat.gd,
##   world.gd and abilities.gd ask can_see()).
##
## Vision is an inheritance chain in sim/vision/ (300-line rule), base first:
## vision_base (consts, state, sources) <- vision_queries <- vision_stamp <-
## this script (setup and hash). Members resolve on Vision as before.
extends "vision/vision_stamp.gd"


func _init(world_ref) -> void:
	world = world_ref
	_has_vision_range = world.has_method("vision_range")
	_allocate()


# --- Setup ---

## Applies the match fog settings: {"mode": "normal"|"explored"|"off",
## "allow_reveal": bool, "shared_vision": bool, "reveal_map": bool}.
func configure(settings: Dictionary) -> void:
	mode = str(settings.get("mode", "normal"))
	if not MODES.has(mode):
		mode = "normal"
	enabled = mode != "off"
	allow_reveal = bool(settings.get("allow_reveal", allow_reveal))
	shared_vision = bool(settings.get("shared_vision", shared_vision))
	reveal_map = bool(settings.get("reveal_map", false))
	_allocate()
	if mode == "explored":
		_explore_all()
	if enabled:
		update(true)


func _explore_all() -> void:
	_explored.fill(1)
	_explored_count.fill(_n)


## Sets the grid from the map: size in cells, cell size (fixed), the height
## level of every cell (empty = flat) and the top-left corner. Re-stamps
## every source.
func set_grid(width: int, height: int, cell_size: int, cell_levels: PackedInt32Array,
		grid_origin := Vector2i.ZERO) -> void:
	origin = grid_origin
	w = maxi(width, 1)
	h = maxi(height, 1)
	cell = maxi(cell_size, 1)
	levels = cell_levels if cell_levels.size() == w * h else PackedInt32Array()
	var keep_explored := mode == "explored"
	_allocate()
	if keep_explored:
		_explore_all()
	if enabled:
		update(true)


## Height level per map cell from the map's vertex heights (average of the
## four corners). MapData is duck-typed so the sim does not depend on it.
static func levels_from_map(map) -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(map.width * map.height)
	var any_step := false
	var first := 0
	var walls: Array[bool] = []
	for t: Dictionary in map.terrain_types:
		walls.append(bool(t.get("blocks_vision", false)))
	for y in map.height:
		for x in map.width:
			var sum: int = map.vertex_height(Vector2i(x, y)) + map.vertex_height(Vector2i(x + 1, y)) \
					+ map.vertex_height(Vector2i(x, y + 1)) + map.vertex_height(Vector2i(x + 1, y + 1))
			var world_h: float = float(sum) / 4.0 * map.height_scale
			var lv := floori(world_h / LEVEL_HEIGHT)
			var t := map.terrain[y * map.width + x] as int
			if t < walls.size() and walls[t]:
				lv = WALL_LEVEL
			out[y * map.width + x] = lv
			if x == 0 and y == 0:
				first = lv
			elif lv != first:
				any_step = true
	return out if any_step else PackedInt32Array()


## Team per player for shared vision (player -> team id). Default: each
## player alone.
func set_teams(teams: Array) -> void:
	world.teams = []
	for p in world.players.size():
		world.teams.append(int(teams[p]) if p < teams.size() else p)
	_rebuild_view_slots()


# --- Hash ---

## Everything here that changes targeting: the settings and every stamp
## (the count grids are a pure function of the stamps).
func hash_into(hsh) -> void:
	hsh.add_int(1 if enabled else 0)
	hsh.add_int(1 if reveal_map else 0)
	hsh.add_int(1 if allow_reveal else 0)
	hsh.add_int(1 if shared_vision else 0)
	for t in world.teams:
		hsh.add_int(int(t))
	if not enabled:
		return
	hsh.add_int(w)
	hsh.add_int(h)
	hsh.add_int(cell)
	hsh.add_int(origin.x)
	hsh.add_int(origin.y)
	var ids := _stamps.keys()
	ids.sort()
	hsh.add_int(ids.size())
	for id: int in ids:
		hsh.add_int(id)
		for v in _stamps[id]:
			hsh.add_int(v)
	for c in _explored_count:
		hsh.add_int(c)
