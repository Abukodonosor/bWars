## Raw game data as the data editor sees it: every record of every type with
## the file it came from, so edits save back to the same place in the same
## layout. The sim's DataLoader reads the same folders and the same folder ->
## type rule, so whatever this saves is what the game loads.
extends RefCounted

signal changed(data_type: String, id: String)

const JsonIO = preload("json_io.gd")
const JsonSchema = preload("json_schema.gd")
## Typed self-reference so `var repo := DataRepo.open(...)` infers its type.
const DataRepo = preload("data_repo.gd")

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


static func open(dir: String, schemas: JsonSchema) -> DataRepo:
	var r: DataRepo = new()
	r.data_dir = dir
	r.schema = schemas
	r.reload()
	return r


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


# --- Edits ---

## Replaces (or creates, or with data == {} deletes) a record. Returns the old
## data ({} if it did not exist), which is all an undo step needs.
func set_record(data_type: String, id: String, data: Dictionary) -> Dictionary:
	var table: Dictionary = _records[data_type]
	var old: Dictionary = table.get(id, {}).get("data", {})
	if data.is_empty():
		if table.has(id):
			var rec: Dictionary = table[id]
			table.erase(id)
			if rec["multi"]:
				_dirty_files[rec["file"]] = true
			else:
				_deleted_files[rec["file"]] = true
				_dirty_files.erase(rec["file"])
	elif table.has(id):
		table[id]["data"] = data.duplicate(true)
		_dirty_files[table[id]["file"]] = true
	else:
		var file := default_file(data_type, id, str(data.get("faction", "")))
		table[id] = {"type": data_type, "id": id, "data": data.duplicate(true), "file": file, "multi": false}
		_deleted_files.erase(file)
		_dirty_files[file] = true
	changed.emit(data_type, id)
	return old


## Where a new record goes, following the layout in docs/BALANCE_NOTES.md:
## units/buildings by faction folder, everything else flat, file name = id.
func default_file(data_type: String, id: String, faction: String) -> String:
	var dir := data_dir.path_join(PLURAL[data_type])
	if data_type in ["unit", "building"] and not faction.is_empty():
		dir = dir.path_join(faction)
	return dir.path_join(id + ".json")


func unique_id(base: String) -> String:
	var all := {}
	for t: String in _records:
		for k: String in _records[t]:
			all[k] = true
	if not all.has(base):
		return base
	var n := 2
	while all.has("%s_%d" % [base, n]):
		n += 1
	return "%s_%d" % [base, n]


## Player text a new record starts with; docs/TEXT_STYLE.md says how to write the real one.
const TEXT_TODO := "To be written: see docs/TEXT_STYLE.md."


## Minimal valid-looking record for "Add": every required field present.
func template(data_type: String, id: String, faction: String) -> Dictionary:
	match data_type:
		"unit":
			return {"id": id, "name": id.capitalize(), "faction": faction, "tier": 1, "hp": 100, "armor": 0,
				"speed": 2.7, "attack": {"dmg": 8, "range": 0.9, "cooldown": 1.5}, "tags": ["ground"],
				"cost": {"food": 50, "minerals": 0}, "build_time": 20,
				"collision": {"radius": 0.4, "mass": 1},
				"description": TEXT_TODO, "tooltip": TEXT_TODO}
		"building":
			return {"id": id, "name": id.capitalize(), "faction": faction, "tier": 1, "hp": 600, "armor": 3,
				"cost": {"food": 0, "minerals": 150}, "build": {"workers_required": 1, "time": 40},
				"produces": [], "mutates": [], "requires": [], "collision": {"footprint": [3, 3]},
				"description": TEXT_TODO, "tooltip": TEXT_TODO}
		"mutation":
			return {"id": id, "from_unit": "", "building": "", "to_unit": "", "cost": {"food": 25, "minerals": 25}, "time": 15,
				"description": TEXT_TODO, "tooltip": TEXT_TODO}
		"hero":
			return {"id": id, "name": id.capitalize(), "faction": faction, "max_level": 10,
				"base_stats": {"hp": 500, "mana": 200, "armor": 2, "speed": 2.8, "attack": {"dmg": 20, "range": 1.0, "cooldown": 1.7}},
				"per_level": {"hp": 60, "mana": 20, "dmg": 3}, "abilities": [], "aura": "",
				"collision": {"radius": 1.0, "mass": 10}, "description": TEXT_TODO, "tooltip": TEXT_TODO}
		"ability":
			return {"id": id, "name": id.capitalize(), "kind": "target", "target": "unit",
				"effects": [{"type": "damage", "amount": 50}], "cooldown": 10, "mana": 50,
				"description": TEXT_TODO, "tooltip": TEXT_TODO}
	return {"id": id}


## Writes every changed file in the data/ layout and removes deleted ones.
## Returns the list of files touched (repo-relative), or errors.
func save() -> Dictionary:
	var written: Array[String] = []
	var errors: Array[String] = []
	var by_file := {}
	for t: String in _records:
		for id: String in _records[t]:
			var rec: Dictionary = _records[t][id]
			by_file.get_or_add(rec["file"], []).append(rec)
	for f: String in _dirty_files:
		var recs: Array = by_file.get(f, [])
		if recs.is_empty():
			_deleted_files[f] = true
			continue
		var value: Variant
		if recs.size() == 1 and not recs[0]["multi"]:
			value = recs[0]["data"]
		else:
			# Multi-object files keep their original order; new ids go last.
			value = _ordered_multi(f, recs)
		var err := JsonIO.write_file(f, value, JsonIO.STYLE_DATA)
		if err != OK:
			errors.append("%s: %s" % [_rel(f), error_string(err)])
		else:
			written.append(_rel(f))
	for f: String in _deleted_files:
		if FileAccess.file_exists(f) and by_file.get(f, []).is_empty():
			DirAccess.remove_absolute(f)
			written.append(_rel(f) + " (deleted)")
	if errors.is_empty():
		_dirty_files.clear()
		_deleted_files.clear()
	return {"written": written, "errors": errors}


func _ordered_multi(file: String, recs: Array) -> Array:
	var order := {}
	var r := JsonIO.read_file(file)
	if r["ok"] and r["value"] is Array:
		for i in r["value"].size():
			if r["value"][i] is Dictionary:
				order[str(r["value"][i].get("id", ""))] = i
	recs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return order.get(a["id"], 1 << 30) < order.get(b["id"], 1 << 30))
	var out: Array = []
	for rec: Dictionary in recs:
		out.append(rec["data"])
	return out


# --- Validation ---

## Schema errors plus cross-reference errors for one record, as
## [{"path", "message"}] with paths like "$.attack.dmg".
func validate_record(data_type: String, data: Dictionary) -> Array[Dictionary]:
	var out := schema.validate(data, data_type)
	if not out.is_empty():
		# Cross-refs on a schema-broken record would only add noise.
		return out
	var refs: Dictionary = REFS.get(data_type, {})
	for field: String in refs:
		if not data.has(field):
			continue
		var targets: Array = refs[field]
		var values: Array = data[field] if data[field] is Array else [data[field]]
		for i in values.size():
			var v := str(values[i])
			if field == "faction" and v == NEUTRAL and data_type != "hero":
				continue
			var found := false
			for t: String in targets:
				found = found or has(t, v)
			if not found:
				var p := "$.%s" % field if not data[field] is Array else "$.%s[%d]" % [field, i]
				out.append({"path": p, "message": "unknown %s id '%s'" % [" or ".join(PackedStringArray(targets)), v]})
	match data_type:
		"mutation":
			if data.get("from_unit") == data.get("to_unit"):
				out.append({"path": "$.to_unit", "message": "from_unit and to_unit are the same unit"})
		"building":
			for i in data.get("mutates", []).size():
				var mid: String = data["mutates"][i]
				var m := get_data("mutation", mid)
				if not m.is_empty() and m.get("building") != data.get("id"):
					out.append({"path": "$.mutates[%d]" % i, "message": "mutation '%s' happens in '%s'" % [mid, m.get("building")]})
		"hero":
			var aura := get_data("ability", str(data.get("aura", "")))
			if not aura.is_empty() and aura.get("kind") != "aura":
				out.append({"path": "$.aura", "message": "ability '%s' is not kind aura" % data["aura"]})
		"ability":
			var kind: String = data.get("kind", "")
			if data.has("target") and kind != "target":
				out.append({"path": "$.target", "message": "only allowed for kind 'target'"})
			if data.has("trigger") and kind != "passive":
				out.append({"path": "$.trigger", "message": "only allowed for kind 'passive'"})
	return out


## Record ids of `data_type` that fail validation, with their first error.
func invalid_ids(data_type: String) -> Dictionary:
	var out := {}
	for id in ids(data_type):
		var errs := validate_record(data_type, get_data(data_type, id))
		if not errs.is_empty():
			out[id] = errs
	return out


## Records that reference `id` (for "used by" and safe delete).
func references_to(id: String) -> Array[String]:
	var out: Array[String] = []
	for t: String in REFS:
		for rid in ids(t):
			var d := get_data(t, rid)
			for field: String in REFS[t]:
				var v: Variant = d.get(field)
				if (v is Array and (v as Array).has(id)) or (v is String and v == id and field != "faction"):
					out.append("%s %s.%s" % [t, rid, field])
	return out
