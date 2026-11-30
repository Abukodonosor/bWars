## Raw game data as the data editor sees it: every record of every type with
## the file it came from, so edits save back to the same place in the same
## layout. The sim's DataLoader reads the same folders and the same folder ->
## type rule, so whatever this saves is what the game loads.
extends "data_repo_base.gd"

const RecordCheck = preload("record_check.gd")
## Typed self-reference so `var repo := DataRepo.open(...)` infers its type.
const DataRepo = preload("data_repo.gd")


static func open(dir: String, schemas: JsonSchema) -> DataRepo:
	var r: DataRepo = new()
	r.data_dir = dir
	r.schema = schemas
	r.reload()
	return r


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
## [{"path", "message"}] with paths like "$.attack.dmg" (record_check.gd).
func validate_record(data_type: String, data: Dictionary) -> Array[Dictionary]:
	return RecordCheck.check(self, data_type, data)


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
