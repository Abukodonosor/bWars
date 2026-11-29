## Expansion sites (the map's "expansion_sites", docs/MAPS.md): base
## locations with their own resource patch. On a map that has sites, colony
## anchors (a race's economy drop-off that is not its town hall: the feeder)
## may only be built inside a site's ring. Town halls are not limited, and
## maps without sites keep the old free placement. Static map data, so not
## part of the state hash.
extends RefCounted

const Fixed = preload("fixed.gd")
const GameData = preload("game_data.gd")

const NOT_ON_SITE := "colonies go on an expansion site (the glowing rings)"

## [{id, pos: Vector2i, radius: int (fixed), richness, layout, player}], map order.
var sites: Array[Dictionary] = []


func load_from(map) -> void:
	sites.clear()
	for s: Dictionary in map.expansion_sites:
		sites.append({
			"id": int(s["id"]),
			"pos": Vector2i(Fixed.from_float(float(s["x"])), Fixed.from_float(float(s["y"]))),
			"radius": Fixed.from_float(float(s.get("radius", 12.0))),
			"richness": str(s.get("richness", "standard")),
			"layout": str(s.get("layout", "")),
			"player": int(s.get("player", -1)),
		})


## The building that founds a colony: an economy drop-off that is not a town
## hall (ant_feeder, spider_feeder, bee_nectar_feeder, ...).
static func is_anchor(def: GameData.BuildingDef) -> bool:
	return def != null and def.role == "economy" and def.is_dropoff() and not def.has_tag("townhall")


## Index of the site whose ring holds `pos`, else -1.
func site_at(pos: Vector2i) -> int:
	for i in sites.size():
		if Fixed.dist(pos, sites[i]["pos"]) <= int(sites[i]["radius"]):
			return i
	return -1


## Why `def` may not stand at `pos` for the site rule, or "".
func placement_error(def: GameData.BuildingDef, pos: Vector2i) -> String:
	if sites.is_empty() or not is_anchor(def):
		return ""
	return "" if site_at(pos) >= 0 else NOT_ON_SITE
