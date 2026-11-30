## Building, mutation, healing and faction definitions, re-exported as
## GameData.BuildingDef, MutationDef, HealingRules and FactionDef (moved out
## of game_data.gd for the 300-line rule).
extends RefCounted

const DataConsts = preload("data_consts.gd")
const UnitDefs = preload("unit_defs.gd")
const EvoDefs = preload("evo_defs.gd")
const UnitDef = UnitDefs.UnitDef
const ExpReq = EvoDefs.ExpReq
const TAG_DROPOFF = DataConsts.TAG_DROPOFF
const MUTATION_TYPE = DataConsts.MUTATION_TYPE
const ANY_UNIT = DataConsts.ANY_UNIT


class BuildingDef:
	var id: String
	var name: String
	## Player-facing text (tooltips, glossary); the sim never reads it.
	var description: String = ""
	var tooltip: String = ""
	var faction: String
	var hp: int
	var armor: int = 0
	## Supply cap this building provides (data field optional, default 0).
	var supply: int = 0
	var tier: int = 1
	var cost: Dictionary = {}
	## 0 = cannot be built by workers (e.g. neutral structures). Ticks with
	## exactly workers_required workers.
	var build_ticks: int = 0
	## Cooperative construction: progress needs workers_required on site;
	## up to workers_max may build, the k-th extra adding build_speedup/k %.
	var workers_required: int = 1
	var workers_max: int = 1
	var build_speedup: int = 0
	## Percent of cost refunded when an unfinished site is cancelled.
	var cancel_refund: int = 75
	var requires: Array[String] = []
	var produces: Array[String] = []
	## Resource id -> amount per minute while finished.
	var income: Dictionary = {}
	## Units that can mutate inside at once (0 = no limit); the rest queue at the door.
	var mutation_slots: int = 0
	## Tunnel entrance settings, or travel_ticks 0 when not a tunnel.
	var tunnel_travel_ticks: int = 0
	var tunnel_capacity: int = 0
	## Fog of war: vision radius and detection radius, fixed-point (data
	## "sight" and "detection"; towers also see as far as they shoot).
	var sight: int = 0
	var detection: int = 0

	## Mercenary tavern: hire radius (fixed-point, 0 = not a tavern) and how
	## many mercenaries one player may hire here per game.
	var tavern_radius: int = 0
	## Race placement rules (sim/placement_rules.gd): must stand within
	## place_gap (edge to edge, fixed) of an own finished building whose id or
	## tag is in place_near; place_dig needs diggable ground.
	var place_near: Array[String] = []
	var place_gap: int = 0
	var place_dig := false
	## Upgrade in place: the next level's id, and the previous level's id
	## (derived by the loader from the other building's upgrades_to).
	var upgrades_to: String = ""
	## Main bases: the base tier this level gives (1, 2); 0 for other buildings.
	var base_tier: int = 0
	## Main base tier the player needs to build this (1 = any).
	var requires_base_tier: int = 1
	var upgrades_from: String = ""
	var tavern_hires: int = 1

	func is_tavern() -> bool:
		return tavern_radius > 0

	func is_tunnel() -> bool:
		return tunnel_travel_ticks > 0
	## Solid footprint: half width/height, fixed-point. radius is the larger
	## half side (spacing and visuals).
	var half_extents := Vector2i(2000, 2000)

	## Build rate in percent of the base rate with `active` workers on site:
	## 0 below workers_required, then +speedup, +speedup/2, +speedup/3, ...
	func build_rate_percent(active: int) -> int:
		if active < workers_required:
			return 0
		var rate := 100
		for k in range(1, mini(active, workers_max) - workers_required + 1):
			rate += build_speedup / k
		return rate
	var radius: int
	var blocks_pathing := true
	var tags: Array[String] = []
	## One of ARMOR_TYPES.
	var armor_type: String = "structure"
	## One of BUILDING_ROLES ("" when data has none): what the building is for
	## (docs/BUILDINGS.md), e.g. for grouping the build menu.
	var role: String = ""
	## A race's main base, T1 or T2 hall (data "is_main_base"; win_conditions.gd).
	var is_main_base := false
	## What it does, in one plain clause, where the derived purpose sentence
	## (client building_purpose.gd) has nothing to say (data "purpose").
	var purpose: String = ""
	## Place in the race's roster (data "slot": house, feeder, healer, melee_tank,
	## ...) and, where a race has two candidates for one build-menu slot,
	## which one takes it (data "slot_hint"; client build_slots.gd).
	var slot: String = ""
	var slot_hint: String = ""
	## Per-building cancel_rules override (sim/cancel_rules.gd); {} = the race's.
	var cancel_rules: Dictionary = {}
	## Defensive buildings (towers, traps): the attack profile, or null.
	## Fights in place once finished; never moves.
	var weapon: UnitDef = null
	## Mercenary camp (data "mercenary"; sim/neutral.gd): hire radius
	## (fixed-point) and offers [{unit, cost, stock, restock_ticks}], or none.
	var merc_radius: int = 0
	var merc_offers: Array[Dictionary] = []

	func is_mercenary() -> bool:
		return not merc_offers.is_empty()

	## Neutral obstacles, caches and spawner structures (data "destructible";
	## sim/neutral.gd). Caches set collision.blocks_pathing false (walk over).
	## dest_loot: loot table or matcher rolled where it falls ("" = none).
	var destructible := false
	var dest_respawn_ticks: int = 0
	var dest_xp: int = 0
	var dest_bounty: Dictionary = {}
	var dest_loot: String = ""
	## {unit, count, interval_ticks, max_alive}, or empty.
	var spawner: Dictionary = {}

	func has_tag(tag: String) -> bool:
		return tags.has(tag)

	## Workers return gathered resources here (hive, nest).
	func is_dropoff() -> bool:
		return tags.has(TAG_DROPOFF)


class MutationDef:
	var id: String
	## Flavour text for tooltips (tech map); no sim effect.
	var description: String = ""
	## A unit type, or ANY_UNIT for infusions and ascensions (any non-worker
	## fighter of the building's faction may enter).
	var from_unit: String
	var building: String
	## "" for an infusion (the unit keeps its type); for an ascension the
	## super form's default unit (the variant is picked on entry).
	var to_unit: String
	## Resource id -> amount, e.g. {"food": 50, "minerals": 25}.
	var cost: Dictionary = {}
	var ticks: int
	## Tier of the mutation (default: the target unit's tier). The plain
	## right-click mutation in a building is its lowest tier one.
	var tier: int = 1
	## Building ids the player must own finished (e.g. a T3 gate).
	var requires: Array[String] = []
	## Research ids the player must have completed (World.complete_research).
	var requires_research: Array[String] = []
	## Main base tier the player needs for this mutation (1 = any).
	var requires_base_tier: int = 1
	## Highest level among the player's heroes must reach this (0 = none).
	var requires_hero_level: int = 0
	## "day" | "night" | "" (any time): when the building accepts the unit.
	var time_of_day: String = ""
	## The new unit keeps the old one's HP ratio (false = comes out at full HP).
	var keep_hp_pct := true
	## Extra trait ids this step grants on top of the building's traits.
	var traits: Array[String] = []
	## MUTATION_TYPE (data/mutations), MUTATION_INFUSE (synthesised per
	## building with traits) or MUTATION_ASCEND (synthesised per super form).
	var kind: int = MUTATION_TYPE
	## Ascensions: the SuperFormDef id.
	var super_form: String = ""
	## Combat experience the unit must have earned (null = none), and the
	## percent of its experience the step uses up.
	var experience: ExpReq = null
	var consume_pct: int = 100
	## Rung on a same-building ladder (Soldier I -> II -> III), display only (0 = none).
	var rank: int = 0
	## What enters: [{"match": unit id or tag (worker, fighter, ranged, melee,
	## any data tag), "count": n}], 1-3 units in all (sim/mutation_inputs.gd).
	## Default: one from_unit. More than one unit = a fusion.
	var inputs: Array[Dictionary] = []
	## What comes out: [{"unit": id, "count": n}]; default one to_unit.
	var outputs: Array[Dictionary] = []
	## How fused units' evolution records combine: "warrior" (the most
	## evolved fighter's), "max" (best of each) or "sum".
	var combine: String = "warrior"
	## Ticks a partial fusion waits for its other inputs (0 = until cancelled).
	var input_timeout: int = 0

	func input_count() -> int:
		var n := 0
		for i: Dictionary in inputs:
			n += int(i["count"])
		return n

	func is_fusion() -> bool:
		return input_count() > 1

	func is_any_source() -> bool:
		return from_unit == ANY_UNIT

	## The unit a `from_type` comes out as ("" infusion = itself).
	func result_for(from_type: String) -> String:
		return from_type if to_unit.is_empty() else to_unit


## Anti-sustain rules for every heal (data/healing/healing_rules.json).
## Defaults mirror the shipped file so tests without it behave the same.
class HealingRules:
	## Each 100 HP a unit is healed makes further healing on it this much
	## weaker (percent, milli), capped at fatigue_max_pct; recovers over time.
	var fatigue_per_100hp_milli: int = 15000
	var fatigue_max_pct: int = 60
	var fatigue_decay_milli_per_tick: int = 500
	## A unit damaged within this many ticks heals at recent_damage_pct.
	var recent_damage_ticks: int = 40
	var recent_damage_pct: int = 70


## What a player starts a match with. Read from the faction file's "start".
class FactionDef:
	var id: String
	var name: String
	var worker: String
	var start_resources: Dictionary = {}
	var start_buildings: Array[String] = []
	## [{"id": unit_id, "count": n}, ...]
	var start_units: Array[Dictionary] = []
	## Heroes a player of this faction may own at once (alive or dead).
	var max_heroes: int = 1
	## Refunds on cancel / demolish (data "cancel_rules"; sim/cancel_rules.gd).
	var cancel_rules: Dictionary = {}
	## Building tier needed for each hero slot (index = heroes already owned).
	var hero_tiers: Array[int] = [1, 2, 3]
