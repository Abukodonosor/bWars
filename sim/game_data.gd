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
	## Fixed-point.
	var attack_range: int = 0
	var attack_cooldown_ticks: int = 0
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
	## 0 = cannot be built by workers (e.g. neutral structures).
	var build_ticks: int = 0
	var requires: Array[String] = []
	var produces: Array[String] = []
	## Resource id -> amount per minute while finished.
	var income: Dictionary = {}
	## Tunnel entrance settings, or travel_ticks 0 when not a tunnel.
	var tunnel_travel_ticks: int = 0
	var tunnel_capacity: int = 0

	func is_tunnel() -> bool:
		return tunnel_travel_ticks > 0
	var radius: int
	var tags: Array[String] = []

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
## Content id -> Array of species ids whose "remove" list drops it (Red Ants
## lose the Venom Nest and Spitter, for example).
var species_removed: Dictionary = {}
## Load/validation problems. A non-empty list means the data must not be used.
var errors: Array[String] = []
## Files skipped because their type is not simulated yet (heroes, maps, ...).
var skipped: Array[String] = []


func is_valid() -> bool:
	return errors.is_empty()


## False for content another species owns, or that this species removes.
## species_id "" is the base faction.
func available_to_species(content_id: String, species_id: String) -> bool:
	if species_only.has(content_id) and not (species_only[content_id] as Array).has(species_id):
		return false
	return not (species_removed.has(content_id) and (species_removed[content_id] as Array).has(species_id))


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
		if not available_to_species(b.id, species_id):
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
