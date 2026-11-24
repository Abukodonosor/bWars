## Shared helpers for editor tests: temp copies of data/ so save tests never
## touch the real files.
extends RefCounted

const Paths = preload("res://editor/core/paths.gd")
const JsonSchema = preload("res://editor/core/json_schema.gd")
const DataRepo = preload("res://editor/core/data_repo.gd")


static func schemas() -> JsonSchema:
	return JsonSchema.load_dir(Paths.schema_dir())


static func temp_dir(tag: String) -> String:
	var d := OS.get_temp_dir().path_join("bugwars_editor_test_%s_%d" % [tag, Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(d)
	return d


static func copy_tree(src: String, dst: String) -> void:
	DirAccess.make_dir_recursive_absolute(dst)
	for f in DirAccess.get_files_at(src):
		DirAccess.copy_absolute(src.path_join(f), dst.path_join(f))
	for sub in DirAccess.get_directories_at(src):
		copy_tree(src.path_join(sub), dst.path_join(sub))


static func remove_tree(dir: String) -> void:
	if not dir.begins_with(OS.get_temp_dir()):
		return
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	for sub in DirAccess.get_directories_at(dir):
		remove_tree(dir.path_join(sub))
	DirAccess.remove_absolute(dir)


## Every file under dir -> its text, keyed by relative path.
static func snapshot_tree(dir: String, prefix: String = "") -> Dictionary:
	var out := {}
	for f in DirAccess.get_files_at(dir):
		out[prefix + f] = FileAccess.get_file_as_string(dir.path_join(f))
	for sub in DirAccess.get_directories_at(dir):
		out.merge(snapshot_tree(dir.path_join(sub), prefix + sub + "/"))
	return out


static func temp_repo(tag: String) -> DataRepo:
	var d := temp_dir(tag)
	copy_tree(Paths.data_dir(), d)
	return DataRepo.open(d, schemas())
