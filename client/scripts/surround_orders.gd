## Surround commands from the client (docs/SURROUND.md): the U button /
## hotkey rings the enemy under the cursor (else the nearest visible enemy
## unit near the selection); Ctrl+right-click on an enemy does the same.
## Shift queues, like every order. Also the tooltip hint for ringed units.
extends RefCounted

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Command = preload("res://sim/command.gd")
const Fixed = preload("res://sim/fixed.gd")

## How far from the selection's centre the button looks for a target.
const PICK_RADIUS := 12 * Fixed.SCALE


static func surround(world: World, player: int, ids: Array[int], target: Entity, shift := false,
		hold_ring := false) -> Array[Command]:
	var out: Array[Command] = []
	if target == null:
		return out
	var ringers: Array[int] = []
	for id in ids:
		var u := world.get_entity(id)
		if u != null and u.is_unit() and u.owner == player and world.surround.order_error(player, u, target).is_empty():
			ringers.append(id)
	if not ringers.is_empty():
		out.append(Command.surround(world.tick, player, ringers, target.id, shift, hold_ring))
	return out


## The enemy unit the button rings: `hovered` when it is one, else the
## nearest visible enemy unit to the selection's centre.
static func button_target(world: World, player: int, ids: Array[int], hovered: Entity) -> Entity:
	if hovered != null and hovered.is_unit() and world.is_hostile(player, hovered.owner) and world.can_see(player, hovered):
		return hovered
	var c := Vector2i.ZERO
	var n := 0
	for id in ids:
		var u := world.get_entity(id)
		if u != null and u.owner == player:
			c += u.position
			n += 1
	if n == 0:
		return null
	c /= n
	var best: Entity = null
	var best_d := PICK_RADIUS + 1
	for e in world.entities():
		if e.is_unit() and e.alive and not e.air and world.is_hostile(player, e.owner) and world.can_see(player, e):
			var d := Fixed.dist(c, e.position)
			if d < best_d:
				best = e
				best_d = d
	return best


## Tooltip line for an encircled unit, "" otherwise.
static func hint(world: World, e: Entity) -> String:
	if e == null or not e.encircled:
		return ""
	var line := "Encircled (%d%% ringed): cannot move" % e.encircle_pct
	if e.isolated:
		line += ", isolated: takes +%d%% damage" % world.encircle.isolated_bonus_pct
	return line
