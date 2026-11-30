## State, file I/O and undo gestures of map_document.gd (split out to keep
## files short). map_document.gd extends this; always instantiate that one.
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
