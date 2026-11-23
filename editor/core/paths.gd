## Repo locations. The editor runs inside the client project (client/editor is
## a symlink to editor/, like client/sim), so the repo root is res://.. .
extends RefCounted


static func repo_root() -> String:
	return ProjectSettings.globalize_path("res://").path_join("..").simplify_path()


static func data_dir() -> String:
	return repo_root().path_join("data")


static func schema_dir() -> String:
	return repo_root().path_join("schema")


static func maps_dir() -> String:
	return repo_root().path_join("maps")


static func client_dir() -> String:
	return repo_root().path_join("client")


## Per-user scratch space for playtest hand-off and editor settings.
static func user_dir() -> String:
	return OS.get_user_data_dir()


static func relative(path: String) -> String:
	var root := repo_root() + "/"
	return path.trim_prefix(root) if path.begins_with(root) else path
