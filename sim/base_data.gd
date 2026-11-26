## The base game without the mod loader: what Mods.load_active returns when
## no mod is enabled. Data comes straight from DataLoader.load_dir(data/)
## (exactly as before mods existed: no overlay merge, no extra data), modes
## and maps are read file by file, and the mod set hash is empty.
extends RefCounted

const DataLoader = preload("data_loader.gd")

## Folders whose files the menus list (factions, species, modes).
const LISTED: Array[String] = ["factions", "species", "modes"]


## Same keys as Mods.load_active: {order, mods, merged {entries}, data,
## modes, maps, hash, errors, notes}.
static func load_base() -> Dictionary:
	var data_dir := DataLoader.default_data_dir()
	var entries: Array[Dictionary] = []
	for folder in LISTED:
		var files: Array[String] = []
		_collect(data_dir.path_join(folder), files)
		files.sort()
		for f in files:
			var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(f))
			if d is Dictionary and d.has("id"):
				# species live under factions/species: list them as species.
				var kind := "species" if f.get_base_dir().get_file() == "species" else folder
				entries.append({"path": f, "folder": kind, "id": str(d["id"]), "data": d, "mod": "base"})
	var modes: Array[Dictionary] = []
	for e in entries:
		if e["folder"] == "modes":
			modes.append(e["data"])
	modes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var oa := int(a.get("order", 1000))
		var ob := int(b.get("order", 1000))
		return oa < ob or (oa == ob and str(a["id"]) < str(b["id"])))
	var maps: Array[String] = []
	var maps_dir := data_dir.path_join("../maps").simplify_path()
	if DirAccess.dir_exists_absolute(maps_dir):
		for f in DirAccess.get_files_at(maps_dir):
			if f.get_extension() == "json":
				maps.append(maps_dir.path_join(f))
	maps.sort()
	return {"order": [] as Array[String], "mods": {}, "merged": {"entries": entries, "errors": [], "notes": []},
		"data": DataLoader.load_dir(data_dir), "modes": modes, "maps": maps, "hash": "", "errors": [], "notes": []}


static func _collect(dir: String, out: Array[String]) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for n in DirAccess.get_files_at(dir):
		if n.get_extension() == "json":
			out.append(dir.path_join(n))
	for sub in DirAccess.get_directories_at(dir):
		_collect(dir.path_join(sub), out)
