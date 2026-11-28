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
extends RefCounted

const Fixed = preload("fixed.gd")
const Entity = preload("entity.gd")

enum { UNEXPLORED, EXPLORED, VISIBLE }
## Shroud modes (match setting "Fog of war").
const MODES: Array[String] = ["normal", "explored", "off"]

## Default vision cell (one map cell) and the grid used before a map sets one.
const DEFAULT_CELL := 2 * Fixed.SCALE
const DEFAULT_GRID := 128
## A height level per this much ground height (world units). Slopes inside
## one level never block sight; a step up of a level does.
const LEVEL_HEIGHT := 1.0
## Level given to terrain with "blocks_vision" (rock walls): no ground source
## stands that high, so walls are never seen except from right next to them.
## Sight still passes over them: there is no line-of-sight ray cast (docs/MAPS.md).
const WALL_LEVEL := 1 << 20
## Visibility events (unit_spotted / unit_lost) are checked for each entity
## once per EVENT_INTERVAL ticks, a slice of entities (by id) per tick.
const EVENT_INTERVAL := 10
## Sight and detection radii of unmoved sources are re-read once per this
## many ticks (staggered by id): day/night changes land within half a second.
const RADIUS_INTERVAL := 10
## Moves of at most this many cells per axis update the stamp by difference.
const MAX_SHIFT := 2

# Stamp record layout (PackedInt32Array per source id).
const S_SLOT := 0
const S_CX := 1
const S_CY := 2
const S_R := 3
const S_LEVEL := 4
const S_DET := 5
const S_AIR := 6
const S_LEN := 7

var world
## Shroud on. Off: everything is visible and nothing is tracked.
var enabled := false
## Everything visible (sandbox / vs-bot reveal). Stealth still needs detection.
var reveal_map := false
## Whether the reveal command is allowed this match (vs bot, sandbox).
var allow_reveal := false
## Allies (same team) share their vision.
var shared_vision := true
## The match setting the shroud started from ("normal", "explored", "off").
var mode := "off"

var cell := DEFAULT_CELL
## World position (fixed) of the grid's top-left corner (maps start at 0,0).
var origin := Vector2i.ZERO
var w := DEFAULT_GRID
var h := DEFAULT_GRID
## Height level per cell (empty = flat map).
var levels := PackedInt32Array()

## Per slot (owner + 1; slot 0 = neutral): counts and memory.
## Flat arrays indexed slot * _n + cell, so writes happen in place (a packed
## array inside an Array would be copied on write).
var _n := DEFAULT_GRID * DEFAULT_GRID
var _slots := 1
var _vis := PackedInt32Array()
var _air := PackedInt32Array()
var _det := PackedInt32Array()
var _explored := PackedByteArray()
var _explored_count := PackedInt32Array()
## Slot -> slots whose vision it uses (itself plus vision-sharing allies).
var _view_slots: Array[PackedInt32Array] = []
## Source id -> stamp record.
var _stamps: Dictionary = {}
## Radius (fixed) -> half widths per row, cached circle shapes.
var _spans: Dictionary = {}
## Per player: entity ids ever seen (for the "first" flag on unit_spotted).
var _ever_seen: Array[Dictionary] = []
## Per player: building id -> last known state while fogged (ghosts).
var _ghosts: Array[Dictionary] = []
var _has_vision_range := false
## Wall time spent in update() and how many updates ran (benchmarks).
var cost_usec := 0
## Bumped whenever a count grid changes (client: rebuild the fog texture only
## when something changed). Not state.
var version := 0
var updates := 0
## Scratch list of candidate columns for _shift.
var _cand := PackedInt32Array()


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


func _allocate() -> void:
	_slots = world.players.size() + 1
	_n = w * h
	_vis = PackedInt32Array()
	_vis.resize(_slots * _n)
	_air = PackedInt32Array()
	_air.resize(_slots * _n)
	_det = PackedInt32Array()
	_det.resize(_slots * _n)
	_explored = PackedByteArray()
	_explored.resize(_slots * _n)
	_ever_seen.clear()
	_ghosts.clear()
	_explored_count.resize(_slots)
	_explored_count.fill(0)
	for p in world.players.size():
		_ever_seen.append({})
		_ghosts.append({})
	_stamps.clear()
	for e: Entity in world._entities:
		e.vision_rec = PackedInt32Array()
		e.vision_pos = Vector2i(-1, -1)
		e.vision_seen = 0
	_rebuild_view_slots()


func _rebuild_view_slots() -> void:
	_view_slots.clear()
	var n: int = world.players.size()
	_view_slots.append(PackedInt32Array([0]))
	for p in n:
		var slots := PackedInt32Array([p + 1])
		if shared_vision:
			for q in n:
				if q != p and allied(p, q):
					slots.append(q + 1)
		_view_slots.append(slots)


## Same team (players only; neutral creeps have no allies).
func allied(a: int, b: int) -> bool:
	if a == b:
		return true
	if a < 0 or b < 0:
		return false
	var t: Array = world.teams
	if a >= t.size() or b >= t.size():
		return false
	return t[a] == t[b]


# --- Per-tick update ---

## Re-stamps every source whose cell, radius, level, detection or layer
## changed, removes stamps of gone sources, then (every EVENT_INTERVAL ticks)
## emits unit_spotted / unit_lost and refreshes ghost buildings.
func update(force := false) -> void:
	if not enabled:
		return
	var t0 := Time.get_ticks_usec()
	_update(force)
	# Diagnostics only (bench_fog.gd); never hashed or read by the sim.
	cost_usec += Time.get_ticks_usec() - t0
	updates += 1


func _update(force: bool) -> void:
	var stamped := 0
	var refresh: int = world.tick % RADIUS_INTERVAL
	for e: Entity in world._entities:
		if not e.alive or e.kind == Entity.Kind.RESOURCE:
			continue
		# Unmoved sources skip everything; sight radius (day/night) is re-read
		# every RADIUS_INTERVAL ticks, staggered by id.
		if e.position == e.vision_pos and not force and not e.hidden and e.id % RADIUS_INTERVAL != refresh:
			if not e.vision_rec.is_empty():
				stamped += 1
			continue
		var o := e.vision_rec
		if not o.is_empty():
			stamped += 1
		elif not force and e.hidden:
			continue
		e.vision_pos = e.position
		var r := 0 if e.hidden else sight(e)
		var det := 0 if e.hidden else detection(e)
		if r <= 0 and det <= 0:
			if not o.is_empty():
				_unstamp(e.id)
				stamped -= 1
			continue
		var lx := e.position.x - origin.x
		var ly := e.position.y - origin.y
		var cx := clampi(lx / cell, 0, w - 1) if lx >= 0 else 0
		var cy := clampi(ly / cell, 0, h - 1) if ly >= 0 else 0
		var lv := 0 if levels.is_empty() else levels[cy * w + cx]
		var air := 1 if e.air else 0
		var slot := e.owner + 1
		if not o.is_empty() and not force:
			if o[S_CX] == cx and o[S_CY] == cy and o[S_R] == r and o[S_LEVEL] == lv \
					and o[S_DET] == det and o[S_AIR] == air and o[S_SLOT] == slot:
				continue
		var rec := PackedInt32Array([slot, cx, cy, r, lv, det, air])
		if not o.is_empty():
			if not force and o[S_R] == r and o[S_LEVEL] == lv and o[S_DET] == det and o[S_AIR] == air \
					and o[S_SLOT] == slot and absi(o[S_CX] - cx) <= MAX_SHIFT and absi(o[S_CY] - cy) <= MAX_SHIFT:
				# A short move: touch only the cells that changed (circle edges
				# and the always-seen 3x3), not the whole circle twice.
				_shift(o, rec)
				_stamps[e.id] = rec
				e.vision_rec = rec
				continue
			_unstamp(e.id)
		else:
			stamped += 1
		_stamps[e.id] = rec
		e.vision_rec = rec
		_apply(rec, 1)
	if _stamps.size() != stamped:
		# Sources that died or left the world since the last update.
		for id: int in _stamps.keys():
			var e: Entity = world._by_id.get(id)
			if e == null or not e.alive:
				_unstamp(id)
	_event_pass(force)


func _unstamp(id: int) -> void:
	_apply(_stamps[id], -1)
	_stamps.erase(id)
	var e: Entity = world._by_id.get(id)
	if e != null:
		e.vision_rec = PackedInt32Array()


## Adds (sign 1) or removes (sign -1) one source's circle.
func _apply(rec: PackedInt32Array, sign: int) -> void:
	version += 1
	var slot := rec[S_SLOT]
	if slot < 0 or slot >= _slots:
		return
	var base := slot * _n
	var cx := rec[S_CX]
	var cy := rec[S_CY]
	var lv := rec[S_LEVEL]
	var flyer := rec[S_AIR] == 1
	var flat := levels.is_empty()
	if rec[S_R] > 0:
		var spans := _span(rec[S_R])
		var rows := spans.size() - 1
		var gained := 0
		for dy in range(-rows, rows + 1):
			var y := cy + dy
			if y < 0 or y >= h:
				continue
			var half := spans[absi(dy)]
			var x0 := maxi(cx - half, 0)
			var x1 := mini(cx + half, w - 1)
			var row := y * w
			if flat or flyer:
				for x in range(x0, x1 + 1):
					var i := base + row + x
					_vis[i] += sign
					if sign > 0 and _explored[i] == 0:
						_explored[i] = 1
						gained += 1
				if not flat:
					for x in range(x0, x1 + 1):
						_air[base + row + x] += sign
				continue
			var near_row := absi(dy) <= 1
			for x in range(x0, x1 + 1):
				var c := row + x
				var i := base + c
				_air[i] += sign
				if levels[c] <= lv or (near_row and absi(x - cx) <= 1):
					_vis[i] += sign
					if sign > 0 and _explored[i] == 0:
						_explored[i] = 1
						gained += 1
		_explored_count[slot] += gained
	if rec[S_DET] > 0:
		var dspans := _span(rec[S_DET])
		var drows := dspans.size() - 1
		for dy in range(-drows, drows + 1):
			var y := cy + dy
			if y < 0 or y >= h:
				continue
			var half := dspans[absi(dy)]
			var row := base + y * w
			for x in range(maxi(cx - half, 0), mini(cx + half, w - 1) + 1):
				_det[row + x] += sign


## Moves one source's stamp from `o` to `n` (same radius, level, layer,
## owner; centres a few cells apart) by applying only the difference. Gives
## exactly the counts of _apply(o, -1) then _apply(n, 1).
func _shift(o: PackedInt32Array, n: PackedInt32Array) -> void:
	version += 1
	var base := o[S_SLOT] * _n
	var ox := o[S_CX]
	var oy := o[S_CY]
	var nx := n[S_CX]
	var ny := n[S_CY]
	var flat := levels.is_empty()
	var masked := not flat and o[S_AIR] == 0
	var lv := o[S_LEVEL]
	if o[S_R] > 0:
		var spans := _span(o[S_R])
		var rows := spans.size() - 1
		var gained := 0
		for y in range(maxi(mini(oy, ny) - rows, 0), mini(maxi(oy, ny) + rows, h - 1) + 1):
			var ody := absi(y - oy)
			var ndy := absi(y - ny)
			var oa := 1
			var ob := 0
			if ody <= rows:
				oa = maxi(ox - spans[ody], 0)
				ob = mini(ox + spans[ody], w - 1)
			var na := 1
			var nb := 0
			if ndy <= rows:
				na = maxi(nx - spans[ndy], 0)
				nb = mini(nx + spans[ndy], w - 1)
			_cand.clear()
			if oa > ob or na > nb or ob < na or nb < oa:
				for x in range(oa, ob + 1):
					_cand.append(x)
				for x in range(na, nb + 1):
					_cand.append(x)
			else:
				for x in range(mini(oa, na), maxi(oa, na)):
					_cand.append(x)
				for x in range(mini(ob, nb) + 1, maxi(ob, nb) + 1):
					_cand.append(x)
			if masked:
				if ody <= 1:
					for x in range(ox - 1, ox + 2):
						if not _cand.has(x):
							_cand.append(x)
				if ndy <= 1:
					for x in range(nx - 1, nx + 2):
						if not _cand.has(x):
							_cand.append(x)
			var row := y * w
			for x in _cand:
				if x < 0 or x >= w:
					continue
				var oin := x >= oa and x <= ob
				var nin := x >= na and x <= nb
				var c := row + x
				var om := oin
				var nm := nin
				if masked:
					var low := levels[c] <= lv
					om = oin and (low or (ody <= 1 and absi(x - ox) <= 1))
					nm = nin and (low or (ndy <= 1 and absi(x - nx) <= 1))
				var i := base + c
				if om != nm:
					if nm:
						_vis[i] += 1
						if _explored[i] == 0:
							_explored[i] = 1
							gained += 1
					else:
						_vis[i] -= 1
				if not flat and oin != nin:
					_air[i] += 1 if nin else -1
		_explored_count[o[S_SLOT]] += gained
	if o[S_DET] > 0:
		var dspans := _span(o[S_DET])
		var drows := dspans.size() - 1
		for y in range(maxi(mini(oy, ny) - drows, 0), mini(maxi(oy, ny) + drows, h - 1) + 1):
			var ody := absi(y - oy)
			var ndy := absi(y - ny)
			var row := base + y * w
			if ody <= drows:
				for x in range(maxi(ox - dspans[ody], 0), mini(ox + dspans[ody], w - 1) + 1):
					_det[row + x] -= 1
			if ndy <= drows:
				for x in range(maxi(nx - dspans[ndy], 0), mini(nx + dspans[ndy], w - 1) + 1):
					_det[row + x] += 1


## Half widths (in cells) of each row of a circle of fixed radius `r`
## centred on a cell centre: row dy covers cells whose centre is within r.
func _span(r: int) -> PackedInt32Array:
	var cached: Variant = _spans.get(r)
	if cached != null:
		return cached
	var out := PackedInt32Array()
	var rows := r / cell
	for dy in rows + 1:
		var rem := r * r - (dy * cell) * (dy * cell)
		out.append(_isqrt(rem) / cell if rem >= 0 else 0)
	_spans[r] = out
	return out


static func _isqrt(n: int) -> int:
	if n <= 0:
		return 0
	var x := int(sqrt(float(n)))
	while x * x > n:
		x -= 1
	while (x + 1) * (x + 1) <= n:
		x += 1
	return x


# --- Sources ---

## Vision radius (fixed-point) of a source right now: unit sight (changed by
## day and night when the clock exists), building sight, 0 for resources.
func sight(e: Entity) -> int:
	if e.kind == Entity.Kind.UNIT:
		if _has_vision_range:
			return world.vision_range(e)
		var ud = world.data.units.get(e.type_id)
		return ud.acquire_range if ud != null else 0
	if e.kind == Entity.Kind.BUILDING:
		var bd = world.data.buildings.get(e.type_id)
		if bd == null:
			return 0
		var r: int = bd.sight
		if bd.weapon != null:
			r = maxi(r, bd.weapon.acquire_range)
		return r
	return 0


## Detection radius (fixed-point): reveals stealthed and burrowed enemies.
func detection(e: Entity) -> int:
	if e.kind == Entity.Kind.UNIT:
		var ud = world.data.units.get(e.type_id)
		return ud.detection if ud != null else 0
	if e.kind == Entity.Kind.BUILDING and not e.constructing:
		var bd = world.data.buildings.get(e.type_id)
		return bd.detection if bd != null else 0
	return 0


static func stealthed(e: Entity) -> bool:
	if e.burrowed:
		return true
	return e.ability_state != null and e.ability_state.has_buff_type("stealth")


static func revealed(e: Entity) -> bool:
	return e.ability_state != null and e.ability_state.has_buff_type("reveal")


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
