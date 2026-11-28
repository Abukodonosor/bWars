## Right-click on an own carrier flyer with ground bugs selected = board it
## (sim/carry.gd): the carrier queues one Load per bug it has room for and the
## bugs walk toward it. Used by orders.gd smart().
extends RefCounted

const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")
const LOAD := "carry_load"


## True when `target` is `player`'s carrier with the Load ability.
static func is_carrier(world, player: int, target: Entity) -> bool:
	return target != null and target.kind == Entity.Kind.UNIT and target.owner == player and target.alive \
		and world.abilities.abilities_of(target).has(LOAD)


## Load casts for the ground bugs among `ids` that fit, plus a move toward the
## carrier. Bugs that do not fit (or cannot be lifted) are left out.
static func board(world, player: int, carrier: Entity, ids: Array[int], shift := false) -> Array[Command]:
	var out: Array[Command] = []
	var carry = world.abilities.carry
	var room: int = carry.capacity(carrier) - carry.used(carrier)
	var walkers: Array[int] = []
	var queued := shift
	for id in ids:
		var u: Entity = world.get_entity(id)
		if u == null or u == carrier or not carry.load_error(carrier, u).is_empty():
			continue
		var need: int = carry.slots_of(u)
		if need > room:
			continue
		room -= need
		var c: Array[int] = [carrier.id]
		out.append(Command.cast(world.tick, player, c, LOAD, u.id, Vector2i.ZERO, queued))
		queued = true
		walkers.append(id)
	if not walkers.is_empty():
		out.append(Command.move(world.tick, player, walkers, carrier.position, shift))
	return out
