## Validated, normalised game definitions.
##
## Everything here is already in sim units (ints, ticks, fixed-point), so the
## World never sees raw JSON or floats.
extends RefCounted


class UnitDef:
	var id: String
	## Display name; falls back to the id.
	var name: String
	var faction: String
	var hp: int
	var armor: int = 0
	## Supply this unit uses (data field optional, default 1).
	var supply: int = 1
	## 0 when the unit has no attack.
	var attack_damage: int = 0
	## ATTACK_MELEE or ATTACK_RANGED.
	var attack_kind: int = ATTACK_MELEE
	## Fixed-point, edge to edge (both radii are added).
	var attack_range: int = 0
	## Fixed-point, edge to edge: ranged units cannot fire at anything closer.
	var attack_min_range: int = 0
	## Ticks from one attack start to the next.
	var attack_cooldown_ticks: int = 0
	## Ticks from attack start to the strike (melee) or launch (ranged).
	var attack_windup_ticks: int = 0
	## Fixed-point units per tick (ranged only).
	var projectile_speed: int = 0
	## Homing projectiles follow the target; ballistic ones fly to where it stood.
	var projectile_homing := true
	## Fixed-point; 0 = single target.
	var splash_radius: int = 0
	## One of DAMAGE_TYPES.
	var damage_type: String = "bite"
	## Target tag -> percent multiplier.
	var bonus_vs: Dictionary = {}
	## One of ARMOR_TYPES.
	var armor_type: String = "medium"
	## Fixed-point distance at which idle / attack-moving units notice enemies.
	var acquire_range: int = 0
	## Layers the attack can hit ("ground", "air"); data default is ground only.
	var attack_targets: Array[String] = ["ground"]
	## True for flying units ("movement": "air").
	var air := false
	## Fixed-point render/height hint for air units.
	var flight_height: int = 0
	## Fixed-point units per tick.
	var speed: int
	var radius: int
	var tags: Array[String] = []
	var cost: Dictionary = {}
	var build_ticks: int
	## Resource taken per trip; 0 means the unit cannot gather.
	var gather_amount: int = 0
	var gather_ticks: int = 0
	## Resource ids this unit may gather; empty means any.
	var gather_resources: Array[String] = []

	func has_tag(tag: String) -> bool:
		return tags.has(tag)

	func can_target_air() -> bool:
		return attack_damage > 0 and attack_targets.has("air")

	func can_target_ground() -> bool:
		return attack_damage > 0 and attack_targets.has("ground")

	func is_ranged() -> bool:
		return attack_kind == ATTACK_RANGED

	func can_gather(resource_id: String) -> bool:
		return gather_amount > 0 and (gather_resources.is_empty() or gather_resources.has(resource_id))


class BuildingDef:
	var id: String
	var name: String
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
	## Tunnel entrance settings, or travel_ticks 0 when not a tunnel.
	var tunnel_travel_ticks: int = 0
	var tunnel_capacity: int = 0

	func is_tunnel() -> bool:
		return tunnel_travel_ticks > 0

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
	var tags: Array[String] = []
	## One of ARMOR_TYPES.
	var armor_type: String = "structure"
	## One of BUILDING_ROLES ("" when data has none): what the building is for
	## (docs/BUILDINGS.md), e.g. for grouping the build menu.
	var role: String = ""
	## Defensive buildings (towers, traps): the attack profile, or null.
	## Fights in place once finished; never moves.
	var weapon: UnitDef = null

	func has_tag(tag: String) -> bool:
		return tags.has(tag)

	## Workers return gathered resources here (hive, nest).
	func is_dropoff() -> bool:
		return tags.has(TAG_DROPOFF)


class MutationDef:
	var id: String
	var from_unit: String
	var building: String
	var to_unit: String
	## Resource id -> amount, e.g. {"food": 50, "minerals": 25}.
	var cost: Dictionary = {}
	var ticks: int


## What a player starts a match with. Read from the faction file's "start".
class FactionDef:
	var id: String
	var name: String
	var worker: String
	var start_resources: Dictionary = {}
	var start_buildings: Array[String] = []
	## [{"id": unit_id, "count": n}, ...]
	var start_units: Array[Dictionary] = []


const ATTACK_MELEE := 0
const ATTACK_RANGED := 1
## Same enums as schema/common.schema.json.
const DAMAGE_TYPES: Array[String] = ["pierce", "chitin", "acid", "poison", "bite"]
const ARMOR_TYPES: Array[String] = ["light", "medium", "armored", "hero", "structure"]
## Same enum as schema/building.schema.json "role".
const BUILDING_ROLES: Array[String] = ["base", "supply", "economy", "mutation", "upgrade", "defense", "utility"]

## Building tag that marks a resource drop-off (hive, nest).
const TAG_DROPOFF := "dropoff"
## Unit tag for gatherers / mutation material.
const TAG_WORKER := "worker"
## Unit tag: may construct buildings of its faction.
const TAG_BUILDER := "builder"
## Unit tag: may dig tunnel entrances.
const TAG_DIGGER := "digger"
## Unit tag: may burrow.
const TAG_BURROW := "burrow"
## Building tag: cannot be targeted or damaged (map structures such as
## neutral tunnel entrances).
const TAG_INVULNERABLE := "invulnerable"

var units: Dictionary = {}       # id -> UnitDef
var buildings: Dictionary = {}   # id -> BuildingDef
var mutations: Dictionary = {}   # id -> MutationDef
var factions: Dictionary = {}    # id -> FactionDef
## Content id -> Array of species ids whose "add" list holds it. Anything in
## here is excluded from the base faction (schema rule).
var species_only: Dictionary = {}
var species: Dictionary = {}      # id -> faction id
## damage_type -> armor_type -> percent (data/combat/damage_table.json).
## Missing pairs (or no table at all) mean 100%.
var damage_table: Dictionary = {}
## Load/validation problems. A non-empty list means the data must not be used.
var errors: Array[String] = []
## Files skipped because their type is not simulated yet (heroes, maps, ...).
var skipped: Array[String] = []


func is_valid() -> bool:
	return errors.is_empty()


## Attack profile of a unit or building type (a building's weapon), or null.
func attack_def(type_id: String) -> UnitDef:
	var u: UnitDef = units.get(type_id)
	if u != null:
		return u
	var b: BuildingDef = buildings.get(type_id)
	return b.weapon if b != null else null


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
		if species_only.has(b.id) and not (species_only[b.id] as Array).has(species_id):
			continue
		if b.is_tunnel() and u.has_tag(TAG_DIGGER) or not b.is_tunnel() and u.has_tag(TAG_BUILDER):
			out.append(b)
	out.sort_custom(func(a: BuildingDef, b: BuildingDef) -> bool:
		return a.tier < b.tier or (a.tier == b.tier and a.id < b.id))
	return out


## Mutations a building offers, sorted by id so lookups are deterministic.
func mutations_for_building(building_id: String) -> Array[MutationDef]:
	var out: Array[MutationDef] = []
	for m: MutationDef in mutations.values():
		if m.building == building_id:
			out.append(m)
	out.sort_custom(func(a: MutationDef, b: MutationDef) -> bool: return a.id < b.id)
	return out


## First mutation of `unit_id` in `building_id`, or null.
func find_mutation(unit_id: String, building_id: String) -> MutationDef:
	for m in mutations_for_building(building_id):
		if m.from_unit == unit_id:
			return m
	return null
