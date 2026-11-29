## What the menus offer, read straight from the repo: maps (maps/*.json),
## factions (data/factions/*.json) and species (data/factions/species/*.json).
## Static and Control-free.
extends RefCounted

## {maps: [{id, label, path, players, info}], factions: [{id, name, description, color}],
##  species: [{id, name, faction, description, color}], errors}
const Parked = preload("res://scripts/parked_factions.gd")
const FactionsList = preload("res://scripts/factions_list.gd")


static func load_all() -> Dictionary:
	var out := {"maps": [], "factions": [], "species": [], "errors": []}
	var root := ProjectSettings.globalize_path("res://").path_join("..").simplify_path()
	for path in _json_files(root.path_join("maps"), out["errors"]):
		var j: Variant = _read(path, out["errors"])
		if j is Dictionary:
			out["maps"].append(map_entry(j, path))
	var fdir := root.path_join("data/factions")
	for path in _json_files(fdir, out["errors"]):
		var d: Variant = _read(path, out["errors"])
		if d is Dictionary:
			var id := str(d.get("id", path.get_file().get_basename()))
			if Parked.is_parked(id):
				continue
			out["factions"].append({"id": id, "name": str(d.get("name", id)),
				"description": str(d.get("description", "")), "color": str(d.get("color", ""))})
	for path in _json_files(fdir.path_join("species"), out["errors"]):
		var d: Variant = _read(path, out["errors"])
		if d is Dictionary:
			var id := str(d.get("id", path.get_file().get_basename()))
			if Parked.is_parked(str(d.get("faction", ""))):
				continue
			out["species"].append({"id": id, "name": str(d.get("name", id)), "faction": str(d.get("faction", "")),
				"description": str(d.get("description", "")), "color": str(d.get("color", ""))})
	for k in ["factions", "species"]:
		(out[k] as Array).sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["id"] < b["id"])
	return out


static func _json_files(dir: String, errors: Array) -> Array[String]:
	var out: Array[String] = []
	if not DirAccess.dir_exists_absolute(dir):
		errors.append("missing folder %s" % dir)
		return out
	for f in DirAccess.get_files_at(dir):
		if f.get_extension() == "json":
			out.append(dir.path_join(f))
	out.sort()
	return out


static func _read(path: String, errors: Array) -> Variant:
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not j is Dictionary:
		errors.append("unreadable %s" % path)
	return j


static func map_entry(j: Dictionary, path: String) -> Dictionary:
	var players := int(j.get("players", 2))
	return {"id": str(j.get("id", path.get_file().get_basename())), "path": path, "players": players,
		"label": str(j.get("name", path.get_file().get_basename())),
		"info": "%s\n%d players, %dx%d%s" % [str(j.get("description", "")), players,
			int(j.get("width", 0)), int(j.get("height", 0)), _sites_note(j)]}


## ", 16 expansion sites" for maps with sites (lobby info), else "".
static func _sites_note(j: Dictionary) -> String:
	var n: int = (j.get("expansion_sites", []) as Array).size() if j.get("expansion_sites") is Array else 0
	return ", %d expansion sites" % n if n > 0 else ""


## Faction colours for factions without a species colour (menu swatches).
const FACTION_COLORS := {"ants": "c0392b", "spiders": "7a5ea8", "bees": "f2b632", "termites": "c9a46a", "centipedes": "7f9a3a", "wasps": "e0a020", "parasites": "8e2436"}


## Playable sides for the faction pickers, from the one race list
## (factions_list.gd): each species, plus every faction that has none.
## {value, faction, species (bool), name, label, description, color}.
static func sides(choices: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r: Dictionary in FactionsList.races(choices):
		out.append({"value": r["value"], "faction": r["faction"], "species": not str(r["species"]).is_empty(),
			"name": r["name"], "label": r["label"], "description": r["description"],
			"color": _color(str(r["color"]), {"id": r["faction"]})})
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
