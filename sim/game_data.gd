## Validated, normalised game definitions.
##
## Everything here is already in sim units (ints, ticks, fixed-point), so the
## World never sees raw JSON or floats.
##
## The definition classes live in sim/game_data/ (300-line rule) and are
## re-exported here, so GameData.UnitDef etc. work as before; the constants
## are inherited from game_data/data_consts.gd.
extends "game_data/data_consts.gd"

const UnitDefs = preload("game_data/unit_defs.gd")
const BuildingDefs = preload("game_data/building_defs.gd")
const EvoDefs = preload("game_data/evo_defs.gd")
const AbilityDefs = preload("game_data/ability_defs.gd")

const UnitDef = UnitDefs.UnitDef
const BuildingDef = BuildingDefs.BuildingDef
const MutationDef = BuildingDefs.MutationDef
const ExpReq = EvoDefs.ExpReq
const StatBlock = EvoDefs.StatBlock
const TraitDef = EvoDefs.TraitDef
const AspectDef = EvoDefs.AspectDef
const ComboDef = EvoDefs.ComboDef
const ElementHookDef = EvoDefs.ElementHookDef
const SetBonusDef = EvoDefs.SetBonusDef
const SuperFormDef = EvoDefs.SuperFormDef
const EffectDef = AbilityDefs.EffectDef
const AbilityDef = AbilityDefs.AbilityDef
const HeroDef = UnitDefs.HeroDef
const HealingRules = BuildingDefs.HealingRules
const FactionDef = BuildingDefs.FactionDef

var units: Dictionary = {}       # id -> UnitDef
var buildings: Dictionary = {}   # id -> BuildingDef
var mutations: Dictionary = {}   # id -> MutationDef
## Evolution (data/evolution): traits, aspects, combos, set bonuses, super
## forms and the element matrix (attacker -> target -> percent).
var traits: Dictionary = {}       # id -> TraitDef
var aspects: Dictionary = {}      # id -> AspectDef
var combos: Dictionary = {}       # id -> ComboDef
var set_bonuses: Dictionary = {}  # id -> SetBonusDef
var super_forms: Dictionary = {}  # id -> SuperFormDef
var element_matrix: Dictionary = {}
var element_hooks: Array[ElementHookDef] = []
## Synthesised steps that are not type mutations: infusions ("infuse_<building>")
## and ascensions ("ascend_<super form>"). Kept apart so code that walks
## data.mutations only ever sees unit -> unit rules.
var evo_steps: Dictionary = {}    # id -> MutationDef
var factions: Dictionary = {}    # id -> FactionDef
var abilities: Dictionary = {}   # id -> AbilityDef
var heroes: Dictionary = {}      # id -> HeroDef (each also in units)
var pickups: Dictionary = {}     # id -> LootDefs.PickupDef (sim/loot_defs.gd)
var loot_tables: Dictionary = {} # id -> LootDefs.LootTableDef
var healing := HealingRules.new()
## Content id -> Array of species ids whose "add" list holds it. Anything in
## here is excluded from the base faction (schema rule).
var species_only: Dictionary = {}
var species: Dictionary = {}      # id -> faction id
## Content id -> Array of species ids whose "remove" list drops it (Red Ants
## lose the Venom Nest and Spitter, for example).
var species_removed: Dictionary = {}
## World clock settings in seconds (data/rules/rules.json "day_night").
## Empty = no rules file: the clock is off (always day).
var day_night: Dictionary = {}
## Surround / isolate constants (data/rules/rules.json "encircle").
var encircle: Dictionary = {}
## damage_type -> armor_type -> percent (data/combat/damage_table.json).
## Missing pairs (or no table at all) mean 100%.
var damage_table: Dictionary = {}
## Neutral raid schedule and wave table (data/neutral/raids, sim/raids.gd), raw.
var raid_rules: Dictionary = {}
## Burning zone rules by id (data/zones, sim/ignition.gd), raw data dictionaries.
var burn_zones: Dictionary = {}
## Research lines by id (data/upgrades, sim/research.gd), raw data dictionaries.
var upgrades: Dictionary = {}
## Load/validation problems. A non-empty list means the data must not be used.
var errors: Array[String] = []
## Files skipped because their type is not simulated yet (maps, ...).
var skipped: Array[String] = []


func is_valid() -> bool:
	return errors.is_empty()


## Attack profile of a unit or building type (a building's weapon), or null.
## Units tagged invulnerable (summoned ground effects such as pools and web
## traps) cannot be targeted or damaged by enemies.
func is_invulnerable_unit(type_id: String) -> bool:
	var u: UnitDef = units.get(type_id)
	return u != null and u.has_tag(TAG_INVULNERABLE)


func attack_def(type_id: String) -> UnitDef:
	var u: UnitDef = units.get(type_id)
	if u != null:
		return u
	var b: BuildingDef = buildings.get(type_id)
	return b.weapon if b != null else null


## False for content another species owns, or that this species removes.
## species_id "" is the base faction.
func available_to_species(content_id: String, species_id: String) -> bool:
	if species_only.has(content_id) and not (species_only[content_id] as Array).has(species_id):
		return false
	return not (species_removed.has(content_id) and (species_removed[content_id] as Array).has(species_id))


## Percent damage `damage_type` does to `armor_type` (100 = full).
func damage_percent(damage_type: String, armor_type: String) -> int:
	return (damage_table.get(damage_type, {}) as Dictionary).get(armor_type, 100)


## Buildings a unit can construct, by tier then id (command card order).
## Tunnel entrances are dug by diggers, so they are listed for diggers only.
func buildable_by(unit_id: String, species_id: String = "") -> Array[BuildingDef]:
	var u: UnitDef = units.get(unit_id)
	var out: Array[BuildingDef] = []
	if u == null:
		return out
	for b: BuildingDef in buildings.values():
		if b.faction != u.faction or b.build_ticks <= 0:
			continue
		# In-place upgrades (main base T2, termite cathedral levels) come from
		# the building's own card, never from a worker's build menu.
		if not b.upgrades_from.is_empty():
			continue
		if not available_to_species(b.id, species_id):
			continue
		if b.is_tunnel() and u.has_tag(TAG_DIGGER) or not b.is_tunnel() and u.has_tag(TAG_BUILDER):
			out.append(b)
	out.sort_custom(func(a: BuildingDef, b: BuildingDef) -> bool:
		return a.tier < b.tier or (a.tier == b.tier and a.id < b.id))
	return out


## A type mutation or a synthesised evolution step by id, or null.
func any_mutation(id: String) -> MutationDef:
	var m: MutationDef = mutations.get(id)
	return m if m != null else evo_steps.get(id)


## Traits a building grants, by id.
func traits_of_building(building_id: String) -> Array[TraitDef]:
	var out: Array[TraitDef] = []
	for t: TraitDef in traits.values():
		if t.building == building_id:
			out.append(t)
	out.sort_custom(func(a: TraitDef, b: TraitDef) -> bool: return a.id < b.id)
	return out


## Aspects a building offers, by id (two = a fork).
func aspects_of_building(building_id: String) -> Array[String]:
	var out: Array[String] = []
	for a: AspectDef in aspects.values():
		if a.buildings.has(building_id):
			out.append(a.id)
	out.sort()
	return out


## Mutation buildings of a faction/species that grant traits, by id: the
## set a super form asks a unit to have visited.
func evolution_buildings(faction: String, species_id: String = "") -> Array[String]:
	var out: Array[String] = []
	for t: TraitDef in traits.values():
		var b: BuildingDef = buildings.get(t.building)
		if b != null and b.faction == faction and available_to_species(b.id, species_id) and not out.has(b.id):
			out.append(b.id)
	out.sort()
	return out


## The super form for a faction/species, or null.
func super_form_for(faction: String, species_id: String = "") -> SuperFormDef:
	var keys := super_forms.keys()
	keys.sort()
	for k: String in keys:
		var f: SuperFormDef = super_forms[k]
		if f.faction == faction and (f.species.is_empty() or f.species.has(species_id)):
			return f
	return null


## Percent damage an `attacker` element deals to a `target` element (100 =
## neutral; "" on either side = no element).
func element_percent(attacker: String, target: String) -> int:
	if attacker.is_empty() or target.is_empty():
		return 100
	return (element_matrix.get(attacker, {}) as Dictionary).get(target, 100)


## Mutations a building offers, sorted by id so lookups are deterministic.
func mutations_for_building(building_id: String) -> Array[MutationDef]:
	var out: Array[MutationDef] = []
	for m: MutationDef in mutations.values():
		if m.building == building_id:
			out.append(m)
	out.sort_custom(func(a: MutationDef, b: MutationDef) -> bool: return a.id < b.id)
	return out


## The default mutation for `unit_id` in `building_id` (right-click): the
## lowest tier one, then the lowest id. Others are picked by id.
func find_mutation(unit_id: String, building_id: String) -> MutationDef:
	var best: MutationDef = null
	for m in mutations_for_building(building_id):
		if m.from_unit == unit_id and (best == null or m.tier < best.tier):
			best = m
	return best


## The infusion a building offers (keep the type, gain its traits), or null.
func infusion_at(building_id: String) -> MutationDef:
	return evo_steps.get(INFUSE_PREFIX + building_id)
