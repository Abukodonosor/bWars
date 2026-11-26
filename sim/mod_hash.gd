## Mod set hash (docs/MODDING.md): sha256 per file, per mod over
## "path<TAB>hash" lines (plus mod.json), then over "id<TAB>version<TAB>content"
## lines in load order; 16 hex digits. Same as tools/modkit.py.
extends RefCounted

const MANIFEST := "mod.json"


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


static func _inside(child: String, parent: String) -> bool:
	return child == parent or child.begins_with(parent + "/")


static func _collect_json(dir_path: String, out: Array[String]) -> void:
	if not DirAccess.dir_exists_absolute(dir_path):
		return
	for name in DirAccess.get_files_at(dir_path):
		if name.get_extension().to_lower() == "json":
			out.append(dir_path.path_join(name))
	for sub in DirAccess.get_directories_at(dir_path):
		if not sub.begins_with("."):
			_collect_json(dir_path.path_join(sub), out)
