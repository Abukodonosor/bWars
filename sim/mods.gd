## Mods: discovery, load order, the data overlay merge and the mod set hash.
## Mirrors tools/modkit.py rule for rule (docs/MODDING.md), so
## `tools/validate.py --mod mods/x` reports what the game loads.
##
## - mods/<id>/mod.json is the manifest (schema/mod.schema.json). Data lives
##   in data_path (default data/), maps in maps_path (default data/maps).
##   Only the base mod may point outside its folder (at the repo's data/ and
##   maps/), so a mod can never read files elsewhere.
## - Load order: base, then the enabled mods in the player's order, each moved
##   after the mods it requires (stable). Missing requirements skip the mod.
## - Merge: definitions are keyed by (type folder, id). New ids are added. An
##   id an earlier layer defined is deep-merged over it when the mod lists
##   "<folder>/<id>" in overrides, otherwise it is a conflict and ignored.
##   Two mods overriding one id is a note: the later one wins.
## - Hash: sha256 per file, per mod over "path<TAB>hash" lines, then over
##   "id<TAB>version<TAB>content" lines in load order; 16 hex digits. Match
##   setup stores it so replays and multiplayer peers can verify the mod set.
extends RefCounted

const DataLoader = preload("data_loader.gd")
const GameData = preload("game_data.gd")
const Rules = preload("rules.gd")

const BASE_MOD := "base"
const MANIFEST := "mod.json"
## Folders that hold one kind of definition (validate.py TYPE_DIRS plus the
## ones the sim skips). The nearest one above a file is its merge type.
const TYPE_FOLDERS: Array[String] = ["units", "buildings", "mutations", "heroes", "abilities", "factions",
	"species", "combat", "healing", "modes", "maps", "loot", "loot_tables", "rules", "evolution"]
const MAX_FILE_BYTES := 4 * 1024 * 1024
const _ID_RE := "^[a-z][a-z0-9_]*$"
const _VERSION_RE := "^[0-9]+\\.[0-9]+\\.[0-9]+$"
const _OVERRIDE_RE := "^[a-z_]+/[a-z][a-z0-9_]*$"


## Repo mods/ folder (next to data/ and maps/).
static func default_mods_dir() -> String:
	return ProjectSettings.globalize_path("res://").path_join("../mods").simplify_path()


## Reads a manifest. Returns {id, name, version, author, description,
## requires, load_order, overrides, root, data_dir, maps_dir} or {} with
## the reason appended to `errors`. Checks what the game depends on; the
## full schema check is validate.py's job.
static func read_mod(mod_dir: String, errors: Array) -> Dictionary:
	var path := mod_dir.path_join(MANIFEST)
	var text := FileAccess.get_file_as_string(path)
	var m: Variant = JSON.parse_string(text) if not text.is_empty() else null
	if not m is Dictionary:
		errors.append("%s: cannot read" % path)
		return {}
	var id := str(m.get("id", ""))
	if not RegEx.create_from_string(_ID_RE).search(id) or id != mod_dir.simplify_path().get_file():
		errors.append("%s: id '%s' must be snake_case and equal the folder name" % [path, id])
		return {}
	var version := str(m.get("version", ""))
	if RegEx.create_from_string(_VERSION_RE).search(version) == null:
		errors.append("%s: version '%s' must look like 1.2.0" % [path, version])
		return {}
	var root := mod_dir.simplify_path()
	var data_dir := root.path_join(str(m.get("data_path", "data"))).simplify_path()
	var maps_dir := root.path_join(str(m.get("maps_path", "data/maps"))).simplify_path()
	if id != BASE_MOD:
		for d in [data_dir, maps_dir]:
			if not _inside(d, root):
				errors.append("%s: data_path and maps_path must stay inside the mod folder" % path)
				return {}
	var overrides: Array[String] = []
	for o: Variant in m.get("overrides", []) if m.get("overrides") is Array else []:
		if RegEx.create_from_string(_OVERRIDE_RE).search(str(o)) != null:
			overrides.append(str(o))
		else:
			errors.append("%s: bad override '%s' (use <folder>/<id>)" % [path, o])
	return {"id": id, "name": str(m.get("name", id)), "version": version, "author": str(m.get("author", "")),
		"description": str(m.get("description", "")), "requires": _str_list(m.get("requires", [])),
		"load_order": int(m.get("load_order", 100)), "overrides": overrides,
		"root": root, "data_dir": data_dir, "maps_dir": maps_dir}


static func _inside(child: String, parent: String) -> bool:
	return child == parent or child.begins_with(parent + "/")


## Every mod under `mods_dir` with a readable manifest, by id.
static func discover(mods_dir: String, errors: Array) -> Dictionary:
	var out := {}
	if not DirAccess.dir_exists_absolute(mods_dir):
		return out
	var dirs := Array(DirAccess.get_directories_at(mods_dir))
	dirs.sort()
	for d: String in dirs:
		if d.begins_with(".") or not FileAccess.file_exists(mods_dir.path_join(d).path_join(MANIFEST)):
			continue
		var m := read_mod(mods_dir.path_join(d), errors)
		if not m.is_empty():
			out[m["id"]] = m
	return out


## base, then `enabled` in order with every mod after its requirements.
static func load_order(enabled: Array, mods: Dictionary, errors: Array) -> Array[String]:
	var wanted: Array[String] = []
	for id: Variant in enabled:
		if str(id) != BASE_MOD and not wanted.has(str(id)):
			wanted.append(str(id))
	var active: Array[String] = []
	for id in wanted:
		if not mods.has(id):
			errors.append("mod '%s': not installed" % id)
			continue
		var missing: Array[String] = []
		for r: String in mods[id]["requires"]:
			if r != BASE_MOD and not wanted.has(r):
				missing.append(r)
		if not missing.is_empty():
			errors.append("mod '%s': needs %s enabled; skipped" % [id, ", ".join(missing)])
			continue
		active.append(id)
	var changed := true
	while changed:
		changed = false
		for id in active.duplicate():
			for r: String in mods[id]["requires"]:
				if r != BASE_MOD and not active.has(r):
					errors.append("mod '%s': a required mod was skipped; skipped too" % id)
					active.erase(id)
					changed = true
					break
	var order: Array[String] = []
	if mods.has(BASE_MOD):
		order.append(BASE_MOD)
	var pending := active.duplicate()
	while not pending.is_empty():
		var placed := false
		for id: String in pending:
			var ready := true
			for r: String in mods[id]["requires"]:
				if r != BASE_MOD and not order.has(r):
					ready = false
			if ready:
				order.append(id)
				pending.erase(id)
				placed = true
				break
		if not placed:
			errors.append("mods %s: require each other in a cycle; skipped" % ", ".join(pending))
			break
	return order


## Merged definitions of the mods in `order`: {entries: [{path, folder, id,
## data, mod}], errors, notes, maps: [abs paths], loaded: [mod ids]}.
## Entries keep first-appearance order (base files in sorted path order), so
## base alone loads exactly like DataLoader.load_dir(data/).
static func merge(order: Array[String], mods: Dictionary) -> Dictionary:
	var entries: Array[Dictionary] = []
	var index := {}
	var errors: Array[String] = []
	var notes: Array[String] = []
	var maps: Array[String] = []
	var overridden_by := {}
	for mid in order:
		var mod: Dictionary = mods[mid]
		var declared: Array = mod["overrides"]
		var used := {}
		var files: Array[String] = []
		_collect_json(mod["data_dir"], files)
		files.sort()
		for f in files:
			var root: Variant = _parse(f, errors, mid)
			if root == null:
				continue
			var folder := _type_folder(f.trim_prefix(mod["data_dir"] + "/"))
			if folder == "maps":
				continue  # maps are whole files, listed below
			for item: Variant in (root if root is Array else [root]):
				if not item is Dictionary:
					errors.append("[%s] %s: definitions must be objects" % [mid, f])
					continue
				var id := str(item.get("id", ""))
				var key := "%s/%s" % [folder, id]
				if id.is_empty() or folder.is_empty():
					entries.append({"path": f, "folder": folder, "id": id, "data": item, "mod": mid})
					continue
				if not index.has(key):
					index[key] = entries.size()
					entries.append({"path": f, "folder": folder, "id": id, "data": item, "mod": mid})
					continue
				var prev: Dictionary = entries[index[key]]
				if prev["mod"] == mid:
					errors.append("[%s] %s: duplicate id '%s' in the mod" % [mid, f, id])
					continue
				if not declared.has(key):
					errors.append("[%s] %s: conflict: %s is already defined by '%s'; list it in overrides to change it"
						% [mid, f, key, prev["mod"]])
					continue
				used[key] = true
				if overridden_by.has(key):
					notes.append("%s: overridden by both '%s' and '%s'; '%s' loads later and wins"
						% [key, overridden_by[key], mid, mid])
				overridden_by[key] = mid
				entries[index[key]] = {"path": f, "folder": folder, "id": id, "mod": mid,
					"data": Rules.merge(prev["data"], item)}
		var unused: Array = declared.filter(func(k: String) -> bool: return not used.has(k))
		unused.sort()
		for k: String in unused:
			notes.append("[%s] overrides lists %s, but the mod does not define it" % [mid, k])
		if DirAccess.dir_exists_absolute(mod["maps_dir"]):
			var mfiles := Array(DirAccess.get_files_at(mod["maps_dir"]))
			mfiles.sort()
			for f: String in mfiles:
				if f.get_extension() == "json":
					maps.append(mod["maps_dir"].path_join(f))
	return {"entries": entries, "errors": errors, "notes": notes, "maps": maps, "loaded": order.duplicate()}


static func _parse(path: String, errors: Array, mid: String) -> Variant:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > MAX_FILE_BYTES:
		errors.append("[%s] %s: cannot open or too large" % [mid, path])
		return null
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK:
		errors.append("[%s] %s:%d: %s" % [mid, path, json.get_error_line(), json.get_error_message()])
		return null
	return json.data


## Nearest type folder above a data-relative path, or "".
static func _type_folder(rel: String) -> String:
	var parts := rel.get_base_dir().split("/")
	for i in range(parts.size() - 1, -1, -1):
		if TYPE_FOLDERS.has(parts[i]):
			return parts[i]
	return ""


static func _collect_json(dir_path: String, out: Array[String]) -> void:
	if not DirAccess.dir_exists_absolute(dir_path):
		return
	for name in DirAccess.get_files_at(dir_path):
		if name.get_extension().to_lower() == "json":
			out.append(dir_path.path_join(name))
	for sub in DirAccess.get_directories_at(dir_path):
		if not sub.begins_with("."):
			_collect_json(dir_path.path_join(sub), out)


static func _str_list(v: Variant) -> Array[String]:
	var out: Array[String] = []
	if v is Array:
		for x: Variant in v:
			out.append(str(x))
	return out


# --- Loading ---

## The sim's GameData from merged entries (modes and maps are skipped by the
## loader and read through modes() / the maps list).
static func game_data(merged: Dictionary) -> GameData:
	return DataLoader.load_entries(merged["entries"])


## Mode files of the merged set, sorted for the picker (order, then id).
static func modes(merged: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e: Dictionary in merged["entries"]:
		if e["folder"] == "modes" and e["data"] is Dictionary and not str(e["id"]).is_empty():
			out.append(e["data"])
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var oa := int(a.get("order", 1000))
		var ob := int(b.get("order", 1000))
		return oa < ob or (oa == ob and str(a["id"]) < str(b["id"])))
	return out


## Everything a match needs from the active mods in one call:
## {order, merged, data (GameData), modes, maps, hash, errors, notes}.
static func load_active(enabled: Array, mods_dir: String = "") -> Dictionary:
	var dir := mods_dir if not mods_dir.is_empty() else default_mods_dir()
	var errors: Array = []
	var mods := discover(dir, errors)
	var order := load_order(enabled, mods, errors)
	var merged := merge(order, mods)
	errors.append_array(merged["errors"])
	return {"order": order, "mods": mods, "merged": merged, "data": game_data(merged), "modes": modes(merged),
		"maps": merged["maps"], "hash": set_hash(order, mods), "errors": errors, "notes": merged["notes"]}


# --- Hash ---

static func content_hash(mod: Dictionary) -> String:
	var files := {}
	for pair in [["data", mod["data_dir"]], ["maps", mod["maps_dir"]]]:
		var listed: Array[String] = []
		_collect_json(pair[1], listed)
		for f in listed:
			if pair[0] == "maps" and _inside(f, mod["data_dir"]):
				continue
			var rel := f.trim_prefix(str(pair[1]) + "/")
			files["%s/%s" % [pair[0], rel]] = f
	var lines := "%s\t%s\n" % [MANIFEST, FileAccess.get_sha256(str(mod["root"]).path_join(MANIFEST))]
	var keys := files.keys()
	keys.sort()
	for k: String in keys:
		lines += "%s\t%s\n" % [k, FileAccess.get_sha256(files[k])]
	return lines.sha256_text()


## The mod set hash a match stores (16 hex digits); same as tools/modkit.py.
static func set_hash(order: Array[String], mods: Dictionary) -> String:
	var lines := ""
	for mid in order:
		lines += "%s\t%s\t%s\n" % [mid, mods[mid]["version"], content_hash(mods[mid])]
	return lines.sha256_text().substr(0, 16)
