## Where the repo's shared folders (data/, maps/, schema/, tools/demo_script.json)
## are read from. From source they sit beside client/, i.e. res://.. on disk.
## An exported build has no repo beside it: client/data, client/maps,
## client/schema and client/tools are symlinks so the exporter packs those
## files into the .pck, where they live at res://<rel>.
extends RefCounted


## `rel` is relative to the repo root, e.g. "data" or "maps/twin_hollows.json".
static func path(rel: String) -> String:
	if OS.has_feature("template"):
		return "res://".path_join(rel)
	return ProjectSettings.globalize_path("res://").path_join("..").path_join(rel).simplify_path()


static func root() -> String:
	if OS.has_feature("template"):
		return "res://"
	return ProjectSettings.globalize_path("res://").path_join("..").simplify_path()
