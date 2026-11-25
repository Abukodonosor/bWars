## Every command-card hotkey and slot in one table, so keys are easy to
## change and a test can prove no card ever shows the same key twice.
##
## Layout (WC3 style: an order is always in the same slot, so muscle memory
## works across units):
##   row 0   Move  M    Stop  S    Hold  H        Attack A
##   row 1   Patrol P   Gather G   Build B        Mutate T / Burrow D
##   row 2   abilities Q W E R (heroes and casters)
## Heroes cannot gather, build or mutate; their row 1 holds the 5th ability
## (T), the Spell Book (K: every ability, unlocks and forms included) and
## Learn (L) while skill points are unspent. Ability keys beyond these come
## from ability_orders.gd (T D F Z C Y) and stay valid on the main card.
##
## Building cards: what it trains, then the mutations it offers, on
## W E R T Y (first unit W: the Hive trains workers on W).
## Sub-pages (Build, Mutate) use the letters below, unique per page; Esc backs
## out. Keys are letters by name: a key is free to reuse on another card.
extends RefCounted

## action -> [slot, key] on a unit's main card.
const ORDERS := {
	"move": [0, "M"], "stop": [1, "S"], "hold": [2, "H"], "attack": [3, "A"],
	"patrol": [4, "P"], "gather": [5, "G"], "build_page": [6, "B"],
	"mutate_page": [7, "T"], "burrow": [7, "D"], "unburrow": [7, "D"],
}
## Extra keys that press the same order (SC2 habit).
const ALIASES := {"X": "S"}

## Hero main card extras (slots are on row 1, where gather/build/mutate sit
## for workers).
const SPELLBOOK := [6, "K"]
const LEARN := [7, "L"]
## Ability hotkey -> fixed slot. Other castable abilities fill free slots.
const ABILITY_SLOTS := {"Q": 8, "W": 9, "E": 10, "R": 11, "T": 5}

## Building card: trained units, then offered mutations, in this order.
const PRODUCTION_KEYS := ["W", "E", "R", "T", "Y", "U"]

## Build menu letters by building id (mnemonic); anything missing gets the
## first free letter of its name.
const BUILD := {
	# Ants
	"ant_hive": "V", "ant_house": "H", "ant_feeder": "F", "ant_chitin_forge": "C",
	"ant_venom_nest": "N", "red_ember_nest": "N", "ant_spitter_mound": "S",
	"ant_caste_chamber": "A", "ant_beetle_pen": "B", "ant_royal_altar": "R",
	"ant_upgrade_spire": "E", "ant_tunnel_entrance": "T", "yellow_tunnel_mouth": "M",
	"yellow_tunnel_network": "K",
	# Spiders
	"spider_nest": "N", "spider_house": "H", "spider_feeder": "F", "spider_silk_loom": "L",
	"spider_venom_den": "V", "spider_ambush_burrow": "A", "spider_brood_throne": "B",
	"spider_shrine": "R", "spider_upgrade_spire": "E", "spider_silk_tunnel": "T",
	"spider_web_trap": "W",
}

## Back / cancel on sub-pages.
const BACK := [11, "Esc"]


## Key for `id` from `table`, else the first letter of `name` not in `used`,
## else any free letter.
static func pick(table: Dictionary, id: String, name: String, used: Array) -> String:
	var k: String = table.get(id, "")
	if not k.is_empty() and not used.has(k):
		return k
	for ch in name.to_upper():
		if ch >= "A" and ch <= "Z" and not used.has(ch):
			return ch
	for ch in "QWERTYUIOPASDFGHJKLZXCVBNM":
		if not used.has(ch):
			return ch
	return ""
