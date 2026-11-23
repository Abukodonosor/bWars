## Validated, normalised game definitions.
##
## Everything here is already in sim units (ints, ticks, fixed-point), so the
## World never sees raw JSON or floats.
extends RefCounted


class UnitDef:
	var id: String
	var faction: String
	var hp: int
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

	func can_gather(resource_id: String) -> bool:
		return gather_amount > 0 and (gather_resources.is_empty() or gather_resources.has(resource_id))


class BuildingDef:
	var id: String
	var faction: String
	var hp: int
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


## Building tag that marks a resource drop-off (hive, nest).
const TAG_DROPOFF := "dropoff"
## Unit tag for gatherers / mutation material.
const TAG_WORKER := "worker"

var units: Dictionary = {}       # id -> UnitDef
var buildings: Dictionary = {}   # id -> BuildingDef
var mutations: Dictionary = {}   # id -> MutationDef
## Load/validation problems. A non-empty list means the data must not be used.
var errors: Array[String] = []
## Files skipped because their type is not simulated yet (heroes, maps, ...).
var skipped: Array[String] = []


func is_valid() -> bool:
	return errors.is_empty()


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
