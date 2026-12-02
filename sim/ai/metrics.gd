## Integer combat metrics the bot plans with: damage per second against a
## target, effective HP and a Lanchester-style power (sqrt of eHP x DPS, so a
## group's strength is the square of its summed power). Integer math only, so
## the bot's decisions are as deterministic as the sim.
extends RefCounted

const Fixed = preload("../fixed.gd")
const GameData = preload("../game_data.gd")
const Entity = preload("../entity.gd")

## What a unit without an attack (healer, support) adds to a fight, in DPS:
## it keeps others alive, so it is not worthless.
const SUPPORT_DPS := 9
## Heroes grow with level: power +12% per level above 1 (attributes, abilities).
const HERO_LEVEL_PCT := 12


## Plain DPS x1000 (armor type medium, no armor): for threat ranking.
static func dps_milli(ud: GameData.UnitDef) -> int:
	if ud == null or ud.attack_damage <= 0 or ud.attack_cooldown_ticks <= 0:
		return 0
	return ud.attack_damage * 1000 * Fixed.TICK_RATE / ud.attack_cooldown_ticks


static func ehp(hp: int, armor: int) -> int:
	return hp * (100 + 6 * maxi(armor, 0)) / 100


## Power of a unit type at full HP.
static func type_power(ud: GameData.UnitDef) -> int:
	if ud == null:
		return 0
	var dps := dps_milli(ud) / 1000
	if dps <= 0:
		dps = SUPPORT_DPS
	return Fixed.isqrt(ehp(ud.hp, ud.armor) * dps)


## Power of a live entity at its current HP (heroes scale with level).
static func entity_power(world, e: Entity) -> int:
	if e == null or not e.alive:
		return 0
	var ud: GameData.UnitDef = world.data.attack_def(e.type_id)
	if e.kind == Entity.Kind.BUILDING:
		if ud == null or e.constructing:
			return 0
		var bdef: GameData.BuildingDef = world.data.buildings[e.type_id]
		return Fixed.isqrt(ehp(e.hp, bdef.armor) * maxi(1, dps_milli(ud) / 1000))
	if ud == null:
		return 0
	var dps := dps_milli(ud) / 1000
	if dps <= 0:
		dps = SUPPORT_DPS
	var p := Fixed.isqrt(ehp(e.hp, ud.armor) * dps)
	if world.heroes.is_hero(e):
		p = p * (100 + HERO_LEVEL_PCT * (world.heroes.level_of(e) - 1)) / 100
	return p


## Sum of power over a list of entities.
static func group_power(world, list: Array) -> int:
	var total := 0
	for e: Entity in list:
		total += entity_power(world, e)
	return total

