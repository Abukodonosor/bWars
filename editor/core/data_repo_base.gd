## State, loading and read-only queries of data_repo.gd (split out to keep
## files short). data_repo.gd extends this; always instantiate that one.
extends RefCounted

signal changed(data_type: String, id: String)

const JsonIO = preload("json_io.gd")
const JsonSchema = preload("json_schema.gd")

## Folder name -> data type (same rule as tools/validate.py: nearest wins).
const TYPE_DIRS := {
	"units": "unit", "buildings": "building", "mutations": "mutation", "heroes": "hero",
	"abilities": "ability", "factions": "faction", "species": "species", "camp_presets": "camp_preset",
}
## Types the data editor shows as tabs, in tab order.
const EDITABLE: Array[String] = ["unit", "building", "mutation", "hero", "ability"]
const PLURAL := {"unit": "units", "building": "buildings", "mutation": "mutations", "hero": "heroes",
	"ability": "abilities", "faction": "factions", "species": "species", "camp_preset": "camp_presets"}
const NEUTRAL := "neutral"
## Field -> data types its ids point at (mirrors validate.py's CrossRefChecker).
const REFS := {
	"unit": {"faction": ["faction"], "abilities": ["ability"]},
	"building": {"faction": ["faction"], "produces": ["unit", "hero"], "mutates": ["mutation"], "requires": ["building"]},
	"mutation": {"from_unit": ["unit"], "building": ["building"], "to_unit": ["unit"], "requires": ["building"]},
	"hero": {"faction": ["faction"], "abilities": ["ability"], "aura": ["ability"]},
	"ability": {},
}

var data_dir := ""
var schema: JsonSchema
## type -> id -> record {"type", "id", "data", "file", "multi"}
var _records: Dictionary = {}
var load_errors: Array[String] = []
## Absolute paths of files to delete on save (record removed from a one-object file).
var _deleted_files: Dictionary = {}
## Files that need writing on save.
var _dirty_files: Dictionary = {}


func reload() -> void:
	_records.clear()
	for t: String in PLURAL:
		_records[t] = {}
	load_errors.clear()
	_deleted_files.clear()
	_dirty_files.clear()
	var files: Array[String] = []
	_collect(data_dir, files)
	files.sort()
	for f in files:
		var t := type_for_path(f)
		if t.is_empty():
			continue
		var r := JsonIO.read_file(f)
		if not r["ok"]:
			load_errors.append("%s:%d: %s" % [_rel(f), r["line"], r["error"]])
			continue
		var items: Array = r["value"] if r["value"] is Array else [r["value"]]
		for item: Variant in items:
			if item is Dictionary and item.get("id") is String:
				_records[t][item["id"]] = {"type": t, "id": item["id"], "data": item,
						"file": f, "multi": r["value"] is Array}
			else:
				load_errors.append("%s: entry without a string id" % _rel(f))


func _collect(dir: String, out: Array[String]) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.get_extension() == "json":
			out.append(dir.path_join(f))
	for sub in DirAccess.get_directories_at(dir):
		if not sub.begins_with("."):
			_collect(dir.path_join(sub), out)


func type_for_path(path: String) -> String:
	var parts := _rel(path).get_base_dir().split("/", false)
	for i in range(parts.size() - 1, -1, -1):
		if TYPE_DIRS.has(parts[i]):
			return TYPE_DIRS[parts[i]]
	return ""


func _rel(path: String) -> String:
	return path.trim_prefix(data_dir + "/")


# --- Queries ---

func ids(data_type: String) -> Array[String]:
	var out: Array[String] = []
	for k: String in _records.get(data_type, {}):
		out.append(k)
	out.sort()
	return out


func has(data_type: String, id: String) -> bool:
	return _records.get(data_type, {}).has(id)


## The record's data. Treat as read-only; change it through set_record().
func get_data(data_type: String, id: String) -> Dictionary:
	var rec: Dictionary = _records.get(data_type, {}).get(id, {})
	return rec.get("data", {})


func file_of(data_type: String, id: String) -> String:
	return _records.get(data_type, {}).get(id, {}).get("file", "")


func factions() -> Array[String]:
	var out := ids("faction")
	out.append(NEUTRAL)
	return out


## The faction of a record; mutations take theirs from to_unit.
func faction_of(data_type: String, id: String) -> String:
	var d := get_data(data_type, id)
	if data_type == "mutation":
		return str(get_data("unit", str(d.get("to_unit", ""))).get("faction", ""))
	return str(d.get("faction", ""))


func is_dirty() -> bool:
	return not _dirty_files.is_empty() or not _deleted_files.is_empty()
