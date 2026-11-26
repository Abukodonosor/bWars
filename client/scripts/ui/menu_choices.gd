## What the menus offer, read from the active mods (base = data/ and maps/):
## maps, factions, species, modes. Static and Control-free.
extends RefCounted

const Mods = preload("res://sim/mods.gd")
const ModsScreen = preload("res://scripts/ui/mods_screen.gd")

## {maps: [{id, label, path, players, info}], factions: [{id, name, description}],
##  species: [{id, name, faction, description}], modes: [mode dicts], errors}
static func load_all() -> Dictionary:
	var active := Mods.load_active(ModsScreen.load_enabled())
	var out := {"maps": [], "factions": [], "species": [], "modes": active["modes"], "errors": active["errors"]}
	var files: Array = (active["maps"] as Array).duplicate()
	if files.is_empty():
		var dir := ProjectSettings.globalize_path("res://").path_join("../maps").simplify_path()
		if DirAccess.dir_exists_absolute(dir):
			for f in DirAccess.get_files_at(dir):
				files.append(dir.path_join(f))
	files.sort_custom(func(a: String, b: String) -> bool: return a.get_file() < b.get_file())
	for path: String in files:
		if path.get_extension() != "json":
			continue
		var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if j is Dictionary:
			out["maps"].append(map_entry(j, path))
	for e: Dictionary in active["merged"]["entries"]:
		if not e["data"] is Dictionary:
			continue
		var d: Dictionary = e["data"]
		if e["folder"] == "factions" and e["id"] != "":
			out["factions"].append({"id": str(e["id"]), "name": str(d.get("name", e["id"])),
				"description": str(d.get("description", "")), "color": str(d.get("color", ""))})
		elif e["folder"] == "species" and e["id"] != "":
			out["species"].append({"id": str(e["id"]), "name": str(d.get("name", e["id"])),
				"faction": str(d.get("faction", "")), "description": str(d.get("description", "")),
				"color": str(d.get("color", ""))})
	for k in ["factions", "species"]:
		(out[k] as Array).sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["id"] < b["id"])
	return out


static func map_entry(j: Dictionary, path: String) -> Dictionary:
	var players := int(j.get("players", 2))
	return {"id": str(j.get("id", path.get_file().get_basename())), "path": path, "players": players,
		"label": str(j.get("name", path.get_file().get_basename())),
		"info": "%s\n%d players, %dx%d" % [str(j.get("description", "")), players,
			int(j.get("width", 0)), int(j.get("height", 0))]}


## Faction colours for factions without a species colour (menu swatches).
const FACTION_COLORS := {"ants": "c0392b", "spiders": "7a5ea8", "bees": "f2b632"}


## Playable sides for the faction pickers: each species, plus every faction
## that has none. {value, faction, species (bool), name, description, color}.
static func sides(choices: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for f: Dictionary in choices["factions"]:
		var list := species_of(choices["species"], f["id"])
		for s: Dictionary in list:
			out.append({"value": s["id"], "faction": f["id"], "species": true, "name": s["name"],
				"description": s["description"] if not str(s["description"]).is_empty() else f["description"],
				"color": _color(s.get("color", ""), f)})
		if list.is_empty():
			out.append({"value": f["id"], "faction": f["id"], "species": false, "name": f["name"],
				"description": f["description"], "color": _color(f.get("color", ""), f)})
	return out


static func _color(hex: String, f: Dictionary) -> Color:
	if Color.html_is_valid(hex):
		return Color.html(hex)
	return Color.html(str(FACTION_COLORS.get(f["id"], "a8906a")))


## Species of one faction, for the species dropdown ("" = the base faction).
static func species_of(species: Array, faction_id: String) -> Array:
	return species.filter(func(s: Dictionary) -> bool: return s["faction"] == faction_id)


## The --you / --ai value for a faction and species pick.
static func side_value(faction_id: String, species_id: String) -> String:
	return species_id if not species_id.is_empty() else faction_id
