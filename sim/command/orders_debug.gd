## Command factories moved out of command.gd (300-line rule): sandbox debug commands.
## Code is verbatim; command.gd forwards each one, so Command.X still works.
## _make and Type resolve to Command's own (instances are Commands).
extends RefCounted

const Command = preload("res://sim/command.gd")
const Type = Command.Type


static func _make(t: Command.Type, at_tick: int, by_player: int, ids: Array[int], shift: bool):
	return Command._make(t, at_tick, by_player, ids, shift)


# --- Sandbox debug commands ---
# Only a World with sandbox = true applies these (sim/sandbox.gd); any other
# World rejects them, so normal matches and replays cannot be bent by them.
# They are still ordinary Commands: scheduled by tick, logged, replayable.

static func _debug(at_tick: int, by_player: int, op: String, ids: Array[int] = [] as Array[int]):
	var c = _make(Type.DEBUG, at_tick, by_player, ids, false)
	c.debug_op = op
	return c


## Spawns `count` of a unit, hero or (finished) building for `owner` at `pos`
## (units spread to free spots around it).
static func debug_spawn(at_tick: int, by_player: int, type: String, owner: int, pos: Vector2i, count := 1):
	var c = _debug(at_tick, by_player, "spawn")
	c.type_id = type
	c.target_id = owner
	c.target_pos = pos
	c.amount = count
	return c


## Adds `amount` of every resource to `player`.
static func debug_resources(at_tick: int, by_player: int, player: int, amount: int):
	var c = _debug(at_tick, by_player, "resources")
	c.target_id = player
	c.amount = amount
	return c


## Keeps every resource of `player` topped up while on.
static func debug_unlimited(at_tick: int, by_player: int, player: int, on: bool):
	var c = _debug(at_tick, by_player, "unlimited")
	c.target_id = player
	c.amount = 1 if on else 0
	return c


## Construction, training and hero revives finish on the next tick while on.
static func debug_instant_build(at_tick: int, by_player: int, on: bool):
	var c = _debug(at_tick, by_player, "instant_build")
	c.amount = 1 if on else 0
	return c


## Mutations finish on the next tick while on.
static func debug_instant_mutation(at_tick: int, by_player: int, on: bool):
	var c = _debug(at_tick, by_player, "instant_mutation")
	c.amount = 1 if on else 0
	return c


## Raises a hero to `level` (XP is granted, so level-up rules all apply).
static func debug_hero_level(at_tick: int, by_player: int, hero_id: int, level: int):
	var c = _debug(at_tick, by_player, "hero_level")
	c.target_id = hero_id
	c.amount = level
	return c


static func debug_skill_points(at_tick: int, by_player: int, hero_id: int, points: int):
	var c = _debug(at_tick, by_player, "skill_points")
	c.target_id = hero_id
	c.amount = points
	return c


## Full HP and mana for everything `owner` has (-999 = everyone).
static func debug_heal_all(at_tick: int, by_player: int, owner := -999):
	var c = _debug(at_tick, by_player, "heal_all")
	c.target_id = owner
	return c


## Sets the units' HP to `percent` of max (tour and healer tests).
static func debug_set_hp(at_tick: int, by_player: int, ids: Array[int], percent: int):
	var c = _debug(at_tick, by_player, "set_hp", ids)
	c.amount = percent
	return c


## Kills (with a death event and its effects) any entities, of any owner.
static func debug_kill(at_tick: int, by_player: int, ids: Array[int]):
	return _debug(at_tick, by_player, "kill", ids)


## Removes entities silently: no death event, bounty or XP.
static func debug_remove(at_tick: int, by_player: int, ids: Array[int]):
	return _debug(at_tick, by_player, "remove", ids)


## Removes every unit and building of the other players (neutrals stay).
static func debug_clear_enemy(at_tick: int, by_player: int):
	return _debug(at_tick, by_player, "clear_enemy")


## Units cannot die while on (damage still lands, HP refills at zero).
static func debug_god(at_tick: int, by_player: int, ids: Array[int], on: bool):
	var c = _debug(at_tick, by_player, "god", ids)
	c.amount = 1 if on else 0
	return c


## A passive player's units and towers never attack (target dummies).
static func debug_passive(at_tick: int, by_player: int, player: int, on: bool):
	var c = _debug(at_tick, by_player, "passive")
	c.target_id = player
	c.amount = 1 if on else 0
	return c
