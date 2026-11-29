## The map being edited: a MapData plus its file, undo history and the edit
## operations every tool goes through.
##
## Undo works on whole-map snapshots: simple and impossible to get subtly
## wrong. A 256x256 map is ~330 KB per step, so a full history stays small.
## A gesture (one brush stroke, one drag) is begin_edit() ... commit_edit():
## one undo step however many frames it spans.
extends RefCounted

signal map_replaced
## what: "terrain", "heights", "objects", "meta". rect: touched cells (terrain/heights) or empty.
signal map_changed(what: String, rect: Rect2i)
signal selection_changed

const MapData = preload("res://sim/map_data.gd")
const JsonIO = preload("res://editor/core/json_io.gd")
const History = preload("res://editor/core/history.gd")

enum Brush { RAISE, LOWER, SMOOTH, FLATTEN, PAINT, NOISE }

const LISTS := ["start_locations", "resources", "buildings", "units", "creep_camps", "doodads", "regions", "expansion_sites", "objective_sites", "frames", "triggers"]

var map: MapData
var path := ""
var history := History.new()
## Selected placed-object ids (start locations use -(player + 1)).
var selection: Array[int] = []

var _before: Dictionary = {}
var _edit_label := ""
var _edit_merge := ""
var _flatten_height := 0


func _init() -> void:
	map = MapData.create(64, 64, "untitled")


# --- File ---

func new_map(w: int, h: int, map_id: String, fill_index: int = 0, base_height: int = 0) -> void:
	map = MapData.create(w, h, map_id)
	map.terrain.fill(fill_index)
	map.heights.fill(base_height)
	map.start_locations = [
		{"player": 0, "x": map.cell_size * w * 0.2, "y": map.cell_size * h * 0.2},
		{"player": 1, "x": map.cell_size * w * 0.8, "y": map.cell_size * h * 0.8},
	]
	path = ""
	selection.clear()
	history.clear()
	map_replaced.emit()


## Returns "" on success, else a readable error.
func load_file(file_path: String) -> String:
	var r := JsonIO.read_file(file_path)
	if not r["ok"]:
		return "%s:%d: %s" % [file_path.get_file(), r["line"], r["error"]]
	if not r["value"] is Dictionary:
		return "%s: not a map object" % file_path.get_file()
	var m: MapData = MapData.from_dict(r["value"])
	if not m.is_valid():
		return "%s:\n%s" % [file_path.get_file(), "\n".join(m.errors.slice(0, 8))]
	map = m
	path = file_path
	selection.clear()
	history.clear()
	map_replaced.emit()
	return ""


func save_file(file_path: String) -> String:
	var err := JsonIO.write_file(file_path, map.to_dict(), JsonIO.STYLE_MAP)
	if err != OK:
		return "Cannot write %s: %s" % [file_path, error_string(err)]
	path = file_path
	history.mark_saved()
	return ""


func to_json() -> String:
	return JsonIO.stringify(map.to_dict(), JsonIO.STYLE_MAP) + "\n"


## Structural problems (re-reading the saved form) plus data references.
func problems(data_ids: Dictionary) -> Array[String]:
	var m: MapData = MapData.from_dict(map.to_dict())
	var out: Array[String] = m.errors.duplicate()
	out.append_array(m.check_against(data_ids))
	if map.start_locations.size() < map.players:
		out.append("only %d of %d start locations placed" % [map.start_locations.size(), map.players])
	return out


# --- Undo snapshots ---

func snapshot() -> Dictionary:
	var s := {"terrain": map.terrain.duplicate(), "heights": map.heights.duplicate(),
		"meta": [map.id, map.name, map.description, map.author, map.players, map.terrain_types.duplicate(true)]}
	for key: String in LISTS:
		s[key] = (map.get(key) as Array).duplicate(true)
	return s


func restore(s: Dictionary) -> void:
	map.terrain = (s["terrain"] as PackedByteArray).duplicate()
	map.heights = (s["heights"] as PackedInt32Array).duplicate()
	var meta: Array = s["meta"]
	map.id = meta[0]
	map.name = meta[1]
	map.description = meta[2]
	map.author = meta[3]
	map.players = meta[4]
	map.terrain_types = meta[5].duplicate(true)
	for key: String in LISTS:
		map.set(key, (s[key] as Array).duplicate(true))
	var alive := {}
	for list_name in MapData.OBJECT_LISTS:
		for o: Dictionary in map.get(list_name):
			alive[o["id"]] = true
	for sl in map.start_locations:
		alive[-(int(sl["player"]) + 1)] = true
	selection = selection.filter(func(i: int) -> bool: return alive.has(i))
	for what: String in ["terrain", "heights", "objects", "meta"]:
		map_changed.emit(what, Rect2i())
	selection_changed.emit()


## merge_key: consecutive edits with the same key become one undo step
## (typing into a field, nudging a spin box).
func begin_edit(label: String, merge_key: String = "") -> void:
	if not _edit_label.is_empty():
		commit_edit()
	_before = snapshot()
	_edit_label = label
	_edit_merge = merge_key


func is_editing() -> bool:
	return not _edit_label.is_empty()


func commit_edit() -> void:
	if _edit_label.is_empty():
		return
	var before := _before
	var after := snapshot()
	var label := _edit_label
	_edit_label = ""
	_before = {}
	if _same_snapshot(before, after):
		return
	history.push(label, restore.bind(before), restore.bind(after), _edit_merge)


## Drops the gesture's changes (Esc during a drag).
func cancel_edit() -> void:
	if _edit_label.is_empty():
		return
	var before := _before
	_edit_label = ""
	_before = {}
	restore(before)


func _same_snapshot(a: Dictionary, b: Dictionary) -> bool:
	if a["terrain"] != b["terrain"] or a["heights"] != b["heights"]:
		return false
	for key: String in LISTS:
		if JsonIO.stringify(a[key]) != JsonIO.stringify(b[key]):
			return false
	return JsonIO.stringify(a["meta"]) == JsonIO.stringify(b["meta"])


## One-shot edit: begin, run `change`, commit.
func edit(label: String, change: Callable, merge_key: String = "") -> void:
	begin_edit(label, merge_key)
	change.call()
	commit_edit()


# --- Terrain ---

## Picks the height FLATTEN levels to (at stroke start, like WC3's plateau).
func set_flatten_from(p: Vector2) -> void:
	_flatten_height = roundi(map.height_at(p) / map.height_scale)


## Applies one dab of a brush at world position p. radius in world units,
## strength 0..1. Returns the touched cell rect.
func apply_brush(brush: Brush, p: Vector2, radius: float, strength: float, paint_index: int = 0) -> Rect2i:
	var cs := map.cell_size
	var r_cells := radius / cs
	var cx := p.x / cs
	var cy := p.y / cs
	if brush == Brush.PAINT:
		var x0 := maxi(0, floori(cx - r_cells))
		var y0 := maxi(0, floori(cy - r_cells))
		var x1 := mini(map.width - 1, ceili(cx + r_cells))
		var y1 := mini(map.height - 1, ceili(cy + r_cells))
		var changed := false
		for y in range(y0, y1 + 1):
			for x in range(x0, x1 + 1):
				if Vector2(x + 0.5 - cx, y + 0.5 - cy).length() <= maxf(r_cells, 0.5):
					if map.terrain_index(Vector2i(x, y)) != paint_index:
						map.set_terrain(Vector2i(x, y), paint_index)
						changed = true
		var rect := Rect2i(x0, y0, x1 - x0 + 1, y1 - y0 + 1)
		if changed:
			map_changed.emit("terrain", rect)
		return rect
	var vx0 := maxi(0, floori(cx - r_cells))
	var vy0 := maxi(0, floori(cy - r_cells))
	var vx1 := mini(map.width, ceili(cx + r_cells))
	var vy1 := mini(map.height, ceili(cy + r_cells))
	var old := map.heights.duplicate()
	var step := maxf(1.0, 12.0 * strength)
	for y in range(vy0, vy1 + 1):
		for x in range(vx0, vx1 + 1):
			var d := Vector2(x - cx, y - cy).length()
			if d > r_cells:
				continue
			# Smooth falloff: full effect in the middle, none at the rim.
			var w := 1.0 - smoothstep(0.0, 1.0, d / maxf(r_cells, 0.001))
			var v := Vector2i(x, y)
			var h: int = old[y * (map.width + 1) + x]
			match brush:
				Brush.RAISE:
					map.set_vertex_height(v, h + roundi(step * w))
				Brush.LOWER:
					map.set_vertex_height(v, h - roundi(step * w))
				Brush.FLATTEN:
					map.set_vertex_height(v, roundi(lerpf(h, _flatten_height, clampf(w * strength * 2.0, 0.0, 1.0))))
				Brush.SMOOTH:
					var sum := 0.0
					var n := 0
					for oy in range(-1, 2):
						for ox in range(-1, 2):
							var nx := x + ox
							var ny := y + oy
							if nx >= 0 and ny >= 0 and nx <= map.width and ny <= map.height:
								sum += old[ny * (map.width + 1) + nx]
								n += 1
					map.set_vertex_height(v, roundi(lerpf(h, sum / n, clampf(w * strength * 1.5, 0.0, 1.0))))
				Brush.NOISE:
					var hash_v := absi(hash(Vector3i(x, y, map.heights.size()))) % 100
					map.set_vertex_height(v, h + roundi((hash_v / 50.0 - 1.0) * step * w))
	var rect := Rect2i(vx0, vy0, vx1 - vx0 + 1, vy1 - vy0 + 1)
	map_changed.emit("heights", rect)
	return rect


# --- Objects ---

## Adds a placed object to `list_name` and returns its new id.
func add_object(list_name: String, fields: Dictionary) -> int:
	var o := fields.duplicate(true)
	var oid := map.next_object_id()
	o["id"] = oid
	# Keep "id" first so saved files read naturally.
	var ordered := {"id": oid}
	for k: String in o:
		if k != "id":
			ordered[k] = o[k]
	(map.get(list_name) as Array).append(ordered)
	map_changed.emit("objects", Rect2i())
	return oid


func set_start_location(player: int, p: Vector2) -> void:
	for s in map.start_locations:
		if int(s["player"]) == player:
			s["x"] = _round_pos(p.x)
			s["y"] = _round_pos(p.y)
			map_changed.emit("objects", Rect2i())
			return
	map.start_locations.append({"player": player, "x": _round_pos(p.x), "y": _round_pos(p.y)})
	map.start_locations.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["player"]) < int(b["player"]))
	map_changed.emit("objects", Rect2i())


## The object for a selection id (start locations are negative).
func object(sel_id: int) -> Dictionary:
	if sel_id < 0:
		for s in map.start_locations:
			if int(s["player"]) == -sel_id - 1:
				return s
		return {}
	return map.find_object(sel_id)


func kind_of(sel_id: int) -> String:
	return "start_locations" if sel_id < 0 else map.list_of(sel_id)


func move_object(sel_id: int, p: Vector2) -> void:
	var o := object(sel_id)
	if o.is_empty():
		return
	var clamped := p.clamp(Vector2.ZERO, map.world_size())
	var delta := Vector2(_round_pos(clamped.x), _round_pos(clamped.y)) - Vector2(o["x"], o["y"])
	o["x"] = _round_pos(clamped.x)
	o["y"] = _round_pos(clamped.y)
	# A creep camp drags its creeps and structures along, like WC3 groups.
	if kind_of(sel_id) == "creep_camps":
		for u in map.units + map.buildings:
			if u.get("camp") == sel_id and not selection.has(int(u["id"])):
				u["x"] = _round_pos(clampf(float(u["x"]) + delta.x, 0.0, map.world_size().x))
				u["y"] = _round_pos(clampf(float(u["y"]) + delta.y, 0.0, map.world_size().y))
	map_changed.emit("objects", Rect2i())


func set_field(sel_id: int, key: String, value: Variant) -> void:
	var o := object(sel_id)
	if o.is_empty():
		return
	if value == null:
		o.erase(key)
	else:
		o[key] = value
	map_changed.emit("objects", Rect2i())


## Deletes objects and keeps references consistent: a deleted camp takes its
## creeps and structures with it (WC3 behaviour), and deleting one tunnel end unlinks the other.
func delete_objects(sel_ids: Array) -> void:
	var doomed := {}
	for sid in sel_ids:
		doomed[sid] = true
		if kind_of(sid) == "creep_camps":
			for u in map.units + map.buildings:
				if u.get("camp") == sid:
					doomed[int(u["id"])] = true
	for b in map.buildings:
		if b.has("linked_to") and doomed.has(int(b["linked_to"])) and not doomed.has(int(b["id"])):
			b.erase("linked_to")
			b.erase("tunnel_id")
	map.start_locations = map.start_locations.filter(
		func(s: Dictionary) -> bool: return not doomed.has(-(int(s["player"]) + 1)))
	for list_name in MapData.OBJECT_LISTS:
		map.set(list_name, (map.get(list_name) as Array).filter(
			func(o: Dictionary) -> bool: return not doomed.has(int(o["id"]))))
	selection = selection.filter(func(i: int) -> bool: return not doomed.has(i))
	map_changed.emit("objects", Rect2i())
	selection_changed.emit()


## Links two building entries as a tunnel pair, replacing their old links.
func link_tunnel(a_id: int, b_id: int) -> void:
	var a := map.find_object(a_id)
	var b := map.find_object(b_id)
	if a.is_empty() or b.is_empty() or a_id == b_id:
		return
	for other in [a, b]:
		if other.has("linked_to"):
			var old := map.find_object(int(other["linked_to"]))
			old.erase("linked_to")
			old.erase("tunnel_id")
	var tid := 1
	for bb in map.buildings:
		tid = maxi(tid, int(bb.get("tunnel_id", 0)) + 1)
	a["tunnel_id"] = tid
	b["tunnel_id"] = tid
	a["linked_to"] = b_id
	b["linked_to"] = a_id
	map_changed.emit("objects", Rect2i())


func set_selection(ids: Array) -> void:
	selection.clear()
	for i: Variant in ids:
		selection.append(int(i))
	selection_changed.emit()


## Two decimals keep saved maps short without visible snapping.
static func _round_pos(v: float) -> float:
	return snappedf(v, 0.05)
