## Where each building sits on the Build pages, the same for every race, so
## a player who knows one race finds the supply house, the altar or the
## mutation tower in the same slot (and on the same key) on any other.
## docs/BUILD_SLOTS.md has the table; build_menu.gd fills the card from it.
##
## Slots 0..9 of each page (10 is Tab, 11 Back). A canonical slot is taken
## by the race's building of that kind (from data: role, tags, the roster
## "slot"; "slot_hint" only where a race has two candidates) or stays empty.
## Race-unique buildings fill the unique slots in a stable order: soldier
## buildings on Advanced by fighter class (melee tank first ... capital
## last), others by tier then id; past those, any free slot. Canonical keys
## are reserved on their page, so a unique building never takes one.
extends RefCounted

const GameData = preload("res://sim/game_data.gd")
const Hotkeys = preload("hotkeys.gd")

const PAGES := 2
const PER_PAGE := 10
## [kind, page, slot, key, label]
const CANON := [
	["supply", 0, 0, "H", "Supply house"], ["economy", 0, 1, "F", "Feeder / economy"],
	["altar", 0, 2, "R", "Hero altar"], ["base", 0, 3, "V", "Main base"],
	["tower", 0, 4, "P", "Defense tower"], ["wall", 0, 5, "W", "Wall"],
	["healer", 0, 6, "D", "Healing building"],
	["mutation_main", 1, 0, "M", "First mutation building"], ["mutation_tower", 1, 1, "U", "Mutation tower"],
	["upgrade", 1, 2, "E", "Upgrade spire"],
]
## Unique slots per page, in fill order.
const UNIQUE := [[7, 8, 9], [3, 4, 5, 6, 7, 8, 9]]
## Advanced: a soldier building's roster class picks its slot (3 + index).
const SOLDIER_ORDER := ["melee_tank", "skirmisher", "ranged", "siege", "trap_layer", "flyer_special", "capital"]
const ADVANCED_ROLES := ["mutation", "upgrade"]
## Never given to a building: Esc / Tab are the page keys, X aliases Stop.
const NEVER := ["Esc", "Tab", "X"]


static func page_of(b: GameData.BuildingDef) -> int:
	return 1 if ADVANCED_ROLES.has(b.role) else 0


## {"pages": [[BuildingDef or null] x 10] x 2, "keys": {id: key},
##  "kind": {id: canonical kind or ""}, "overflow": [ids that found no slot]}.
static func layout(all: Array[GameData.BuildingDef]) -> Dictionary:
	var pages: Array = []
	for p in PAGES:
		var row: Array = []
		row.resize(PER_PAGE)
		pages.append(row)
	var keys := {}
	var kind := {}
	var used := {}
	for c: Array in CANON:
		var b := pick(c[0], all, used)
		if b != null:
			pages[c[1]][c[2]] = b
			keys[b.id] = c[3]
			kind[b.id] = c[0]
			used[b.id] = true
	var overflow: Array[String] = []
	for b in _uniques(all, used):
		var p := page_of(b)
		var at := _free_slot(pages[p], p, _preferred(b, p))
		if at < 0:
			overflow.append(b.id)
			continue
		pages[p][at] = b
		kind[b.id] = ""
	for p in PAGES:
		var taken: Array = NEVER.duplicate()
		for c: Array in CANON:
			if c[1] == p:
				taken.append(c[3])
		for b in pages[p]:
			if b != null and not keys.has(b.id):
				keys[b.id] = Hotkeys.pick(Hotkeys.BUILD, b.id, b.name, taken)
				taken.append(keys[b.id])
	return {"pages": pages, "keys": keys, "kind": kind, "overflow": overflow}


## The race's building for canonical `kind`: a slot_hint naming it wins,
## else the first match by tier then id.
static func pick(k: String, all: Array[GameData.BuildingDef], used: Dictionary) -> GameData.BuildingDef:
	var hits: Array[GameData.BuildingDef] = []
	for b in all:
		if not used.has(b.id) and _is(k, b, all):
			hits.append(b)
	if hits.is_empty():
		return null
	for b in hits:
		if b.slot_hint == k:
			return b
	hits.sort_custom(_before)
	return hits[0]


static func _is(k: String, b: GameData.BuildingDef, all: Array[GameData.BuildingDef]) -> bool:
	if not b.slot_hint.is_empty() and b.slot_hint != k:
		return false
	match k:
		"supply":
			return b.role == "supply"
		"economy":
			return b.role == "economy"
		"altar":
			return b.has_tag("altar")
		"base":
			return b.role == "base"
		"tower":
			return b.role == "defense" and not b.has_tag("wall") and not b.has_tag("trap")
		"wall":
			return b.role == "defense" and b.has_tag("wall")
		"healer":
			return b.slot == "healer" and page_of(b) == 0
		"mutation_tower":
			return b.has_tag("mutation_tower")
		"upgrade":
			return b.role == "upgrade"
		"mutation_main":
			# The mutation building the race's tower (or, without one, its
			# upgrade spire) is built from: every race's first step.
			return b.role == "mutation" and not b.has_tag("mutation_tower") and _gate_requires(all).has(b.id)
	return false


static func _gate_requires(all: Array[GameData.BuildingDef]) -> Array:
	for t in ["mutation_tower", "upgrade"]:
		for b in all:
			if (t == "mutation_tower" and b.has_tag(t)) or (t == "upgrade" and b.role == t):
				return b.requires
	return []


static func _uniques(all: Array[GameData.BuildingDef], used: Dictionary) -> Array[GameData.BuildingDef]:
	var out: Array[GameData.BuildingDef] = []
	for b in all:
		if not used.has(b.id):
			out.append(b)
	out.sort_custom(func(a: GameData.BuildingDef, b: GameData.BuildingDef) -> bool:
		var pa := _preferred(a, page_of(a))
		var pb := _preferred(b, page_of(b))
		return pa < pb if pa != pb else _before(a, b))
	return out


## Advanced soldier buildings by class (3 + SOLDIER_ORDER index); else 99.
static func _preferred(b: GameData.BuildingDef, page: int) -> int:
	var i := SOLDIER_ORDER.find(b.slot)
	return 3 + i if page == 1 and i >= 0 else 99


## `want` if free, else the page's first free unique slot, else any free
## slot of the page; -1 when the page is full.
static func _free_slot(row: Array, page: int, want: int) -> int:
	var order: Array = [want] if want < PER_PAGE else []
	order.append_array(UNIQUE[page])
	order.append_array(range(PER_PAGE))
	for at: int in order:
		if row[at] == null:
			return at
	return -1


static func _before(a: GameData.BuildingDef, b: GameData.BuildingDef) -> bool:
	return a.id < b.id if _tier(a) == _tier(b) else _tier(a) < _tier(b)


static func _tier(b: GameData.BuildingDef) -> int:
	return b.requires_base_tier
