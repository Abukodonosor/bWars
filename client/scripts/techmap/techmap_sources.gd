## Where the tech map's inputs come from: the races and species to list
## (stage 1: bees parked) and data/upgrades when it exists. Pure data.
extends RefCounted

const GameData = preload("res://sim/game_data.gd")
const DataLoader = preload("res://sim/data_loader.gd")

## Stage 1 races (bees are parked for stage 2).
const PARKED_FACTIONS: Array[String] = ["bees"]


## Playable sides of a faction ("" = every stage 1 race): its species, or
## the faction itself when it has none.
static func sides_for(d: GameData, faction := "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var fids := d.factions.keys()
	fids.sort()
	for f: String in fids:
		if (not faction.is_empty() and f != faction) or (faction.is_empty() and PARKED_FACTIONS.has(f)):
			continue
		var sp: Array = d.species.keys().filter(func(s: String) -> bool: return d.species[s] == f)
		sp.sort()
		if sp.is_empty():
			out.append({"faction": f, "species": "", "name": (d.factions[f] as GameData.FactionDef).name})
		for s: String in sp:
			out.append({"faction": f, "species": s, "name": s.capitalize()})
	return out


## data/upgrades/*.json when present, else [] (the model shows the planned set).
static func load_upgrades() -> Array:
	var out: Array = []
	var dir := DataLoader.default_data_dir().path_join("upgrades")
	if not DirAccess.dir_exists_absolute(dir):
		return out
	var files := Array(DirAccess.get_files_at(dir))
	files.sort()
	for f: String in files:
		if f.ends_with(".json"):
			var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join(f)))
			if d is Dictionary:
				out.append(d)
	return out
