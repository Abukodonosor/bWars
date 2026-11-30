## Every command-card hotkey and slot in one table, so keys are easy to
## change and a test can prove no card ever shows the same key twice.
##
## Layout (WC3 style: an order is always in the same slot, so muscle memory
## works across units):
##   row 0   Move  M    Stop  S    Hold  H        Attack A
##   row 1   Patrol P   Gather G   Build B        Mutate T / Burrow D
##   row 2   (Cancel Cocoon C)     Surround U     Follow F     Force attack Ctrl+A
## Spells are not on the card: they sit in the centre panel beside the
## stats, keyed Q W E R T D F Z C Y by ability_orders.gd (Ctrl+key or the
## "+" badge learns), and those keys work whatever is on the card.
##
## Building cards: what it trains, then the mutations it offers, on
## W E R T Y (first unit W: the Hive trains workers on W).
## Sub-pages (Build, Mutate) use the letters below, unique per page; Esc backs
## out; Tab switches the Build page between Basic and Advanced (build_menu.gd).
## Keys are letters by name: a key is free to reuse on another card.
extends RefCounted

## action -> [slot, key] on a unit's main card.
const ORDERS := {
	"move": [0, "M"], "stop": [1, "S"], "hold": [2, "H"], "attack": [3, "A"],
	"patrol": [4, "P"], "gather": [5, "G"], "build_page": [6, "B"],
	"mutate_page": [7, "T"], "burrow": [7, "D"], "unburrow": [7, "D"],
	"cancel_cocoon": [8, "C"], "surround": [9, "U"], "follow": [10, "F"],
	# Ctrl+A (game_input_extra.gd): "^A" never matches a plain key press.
	"force_attack": [11, "^A"],
}
## Extra keys that press the same order (SC2 habit).
const ALIASES := {"X": "S"}


## Building card: trained units, then offered mutations, in this order.
const PRODUCTION_KEYS := ["W", "E", "R", "T", "U", "I"]
## Evolution Tree screen: T when the card does not use T (or T on the Evolve page).
const EVOLUTION_TREE := "T"
## Select the next idle worker (Shift or a quick second press: all idle).
## Function keys: F1-F3 heroes, F7 fog of war (reveal on/off, or the vision
## ring where reveal is not allowed), F8 idle workers, F9 collision overlay
## (debug), F10 FPS overlay, F12 help.
const IDLE_WORKERS := "F8"
const FOG_TOGGLE := "F7"

## Building card: set the rally point (WC3's Y), fixed in the last slot.
const RALLY := [11, "Y"]
## Building card: rally as attack-move (A), clear the route (C; Ctrl+Y too).
const RALLY_ATTACK := [10, "A"]
const CLEAR_RALLY := [9, "C"]

## Build menu letters by building id (mnemonic) for race-unique buildings;
## anything missing gets the first free letter of its name. Canonical slots
## (supply H, feeder F, altar R, base V, tower P, wall W, healer D, first
## mutation M, mutation tower U, upgrade E) use build_slots.gd's key on
## every race, whatever this table says.
const BUILD := {
	# Ants
	"ant_hive": "V", "ant_house": "H", "ant_feeder": "F", "ant_chitin_forge": "C",
	"ant_venom_nest": "N", "red_ember_nest": "N", "ant_spitter_mound": "S",
	"ant_caste_chamber": "A", "ant_beetle_pen": "B", "ant_royal_altar": "R",
	"ant_upgrade_spire": "E", "ant_tunnel_entrance": "T", "yellow_tunnel_mouth": "M",
	"yellow_tunnel_network": "K", "ant_healing_den": "D", "ant_mutation_tower": "U",
	"ant_siege_workshop": "W", "ant_skyguard_tower": "G", "ant_satellite_hill": "L",
	# Spiders
	"spider_nest": "N", "spider_house": "H", "spider_web_larder": "F", "spider_web_hub": "J", "spider_snare_line": "K", "spider_silk_loom": "L",
	"spider_venom_den": "V", "spider_ambush_burrow": "A", "spider_brood_throne": "B",
	"spider_shrine": "R", "spider_upgrade_spire": "E", "spider_silk_tunnel": "T",
	"spider_web_trap": "W", "spider_healing_cocoon": "C", "spider_mutation_tower": "U",
	"spider_siege_loom": "S", "spider_web_spire": "P",
	# Termites
	"termite_mound_cathedral": "V", "termite_clay_chamber": "H", "termite_fungus_farm": "F",
	"termite_soldier_gallery": "G", "termite_nursery": "N", "termite_acid_vault": "A",
	"termite_nuptial_spire": "R", "termite_mutation_tower": "U", "termite_upgrade_spire": "E",
	"termite_cocoon_chamber": "C", "termite_ventilation_shaft": "D", "termite_cathedral_nave": "Y", "termite_cathedral_crown": "Z", "termite_acid_cannon_mound": "S",
	"termite_royal_cell": "B", "termite_mud_wall": "W", "termite_spine_tower": "P",
	# Centipedes
	"centipede_hollow": "V", "centipede_house": "H", "centipede_feeder": "F", "centipede_molting_pit": "M",
	"centipede_millipede_den": "N", "centipede_venom_cistern": "C", "centipede_slime_grotto": "G",
	"centipede_mortar_warren": "S", "centipede_deep_nest": "B", "centipede_mutation_tower": "U",
	"centipede_upgrade_spire": "E", "centipede_symbiont_bath": "D", "centipede_glow_spring": "L", "centipede_burrow_hatch": "T", "centipede_altar": "R",
	"centipede_spore_pod": "P", "centipede_chitin_palisade": "W",
	# Wasps
	"wasp_paper_nest": "V", "wasp_paper_cell": "H", "wasp_nectar_cache": "F", "wasp_guard_comb": "G",
	"wasp_raider_comb": "J", "wasp_sting_gallery": "A", "wasp_hornet_loft": "O", "wasp_mud_kiln": "S",
	"wasp_royal_comb": "R", "wasp_mutation_tower": "U", "wasp_paper_spire": "E", "wasp_nectar_hall": "D",
	"wasp_hornet_throne": "B", "wasp_paper_wall": "W", "wasp_sting_turret": "P",
	# Parasites
	"parasite_host_mound": "V", "parasite_egg_clutch": "H", "parasite_blood_pool": "F", "parasite_tick_nursery": "N",
	"parasite_louse_warren": "L", "parasite_flea_pit": "J", "parasite_leech_bog": "G", "parasite_bile_cyst": "S",
	"parasite_engorgement_sac": "B", "parasite_mosquito_mire": "R", "parasite_molting_cyst": "U",
	"parasite_gland_spire": "E", "parasite_transfusion_sac": "D", "parasite_tissue_wall": "W", "parasite_saliva_spitter": "P",
	# Bees
	"bee_hive": "V", "bee_honeycomb": "H", "bee_nectar_feeder": "F", "bee_royal_cell": "R",
	"bee_royal_jelly_lab": "J", "bee_stinger_barracks": "B", "bee_upgrade_spire": "E",
	"bee_watch_tower": "W", "bee_wax_forge": "K",
}

## Back / cancel on sub-pages.
const BACK := [11, "Esc"]
## Building card: the main base's in-place Upgrade (tier 2).
const BASE_UPGRADE := [3, "G"]
## Main base card: the Summon Hero page (first hero at the base).
const SUMMON_HERO := [7, "H"]
## Building card: the Research page button, then the line keys on that page.
const RESEARCH := [8, "Z"]
const RESEARCH_KEYS := ["Q", "W", "E", "R", "T", "A", "S", "D", "F", "G", "Z"]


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
