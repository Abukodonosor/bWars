## The one list of playable races, data-driven: every faction in
## data/factions minus PARKED_FACTIONS (parked_factions.gd), each species of
## a faction as its own race ("Ants (Red)"), a faction without species as
## one race ("Spiders"). Menu, lobby, Quick Match and Random all use it, so a
## new or unparked faction shows up everywhere at once.
##
## A race keeps the sim's two ids: faction (ants) and species (red_ants, or
## "" for a faction without species).
extends RefCounted

const Parked = preload("res://scripts/parked_factions.gd")

const FALLBACK_COLORS := {"ants": "c0392b", "spiders": "7a5ea8", "bees": "f2b632", "termites": "c9a46a", "centipedes": "7f9a3a", "wasps": "e0a020", "parasites": "8e2436"}


## Playable factions from menu choices (menu_choices.load_all()):
## [{id, name, description, color, species: [{id, name, description, color}]}].
static func factions(choices: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for f: Dictionary in choices.get("factions", []):
		if Parked.is_parked(str(f["id"])):
			continue
		var d := f.duplicate()
		d["species"] = (choices.get("species", []) as Array).filter(
			func(s: Dictionary) -> bool: return s["faction"] == f["id"])
		out.append(d)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["id"] < b["id"])
	return out


## Flat race list for one dropdown: [{value (species id, else faction id),
## faction, species (id or ""), label ("Ants (Red)"), name, description,
## color}]. `value` is also what the 1v1 menu's --you / --ai take.
static func races(choices: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for f: Dictionary in factions(choices):
		var fc := str(f.get("color", ""))
		if fc.is_empty():
			fc = str(FALLBACK_COLORS.get(f["id"], "a08060"))
		if (f["species"] as Array).is_empty():
			out.append({"value": f["id"], "faction": f["id"], "species": "", "label": str(f["name"]),
				"name": str(f["name"]), "description": str(f["description"]), "color": fc})
			continue
		for s: Dictionary in f["species"]:
			var sc := str(s.get("color", ""))
			out.append({"value": s["id"], "faction": f["id"], "species": s["id"],
				"label": "%s (%s)" % [f["name"], _short(str(s["name"]), str(f["name"]))], "name": str(s["name"]),
				"description": str(s["description"]) if not str(s["description"]).is_empty() else str(f["description"]),
				"color": sc if not sc.is_empty() else fc})
	return out


## "Red Ants" under "Ants" -> "Red"; a name without the faction word stays.
static func _short(species_name: String, faction_name: String) -> String:
	var s := species_name.replacen(faction_name, "").strip_edges()
	return s if not s.is_empty() else species_name


## {faction id: [species ids]} from loaded GameData, parked factions left out
## (MatchSlots.resolve picks Random from it).
static func from_data(data) -> Dictionary:
	var out := {}
	for f: String in data.factions:
		if not Parked.is_parked(f):
			out[f] = []
	for sp: String in data.species:
		var f := str(data.species[sp])
		if out.has(f):
			(out[f] as Array).append(sp)
	for f: String in out:
		(out[f] as Array).sort()
	return out


## Every --you / --ai value Random may land on (species ids and factions
## without species), sorted.
static func side_values(data) -> Array[String]:
	var out: Array[String] = []
	var by := from_data(data)
	for f: String in by:
		if (by[f] as Array).is_empty():
			out.append(f)
		else:
			for sp: String in by[f]:
				out.append(sp)
	out.sort()
	return out
