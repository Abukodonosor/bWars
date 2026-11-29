## Extra sandbox debug ops (sim/sandbox.gd hands it any op it does not know),
## kept apart so sandbox.gd stays short. Same rules: only a sandbox World
## applies them, they are ordinary queued Commands, deterministic.
##   ignite  sets the named zone units on fire (sim/ignition.gd), or, with no
##           ids, every flammable zone within IGNITE_REACH of target_pos
##   evo_xp  adds `amount` to every combat experience stat (hits, kills,
##           battles, damage, healing) of the named units, so experience
##           gated evolutions (Soldier to Major) can be shown at once
extends RefCounted

const Fixed = preload("fixed.gd")
const Command = preload("command.gd")

const IGNITE_REACH := Fixed.SCALE * 4


static func evo_xp(at_tick: int, by_player: int, ids: Array[int], amount: int):
	var c = Command._debug(at_tick, by_player, "evo_xp", ids)
	c.amount = amount
	return c


static func ignite(at_tick: int, by_player: int, ids: Array[int], pos: Vector2i):
	var c = Command._debug(at_tick, by_player, "ignite", ids)
	c.target_pos = pos
	return c


## Applies `cmd`; false when the op is unknown here too.
static func apply(w, cmd) -> bool:
	match cmd.debug_op:
		"ignite":
			var fire = w.abilities.ignition
			if cmd.unit_ids.is_empty():
				fire._ignite_near(cmd.target_pos, IGNITE_REACH, null)
			for id: int in cmd.unit_ids:
				var z = w.get_entity(id)
				if z != null:
					fire.ignite(z, null)
			return true
		"evo_xp":
			var n := clampi(cmd.amount, 0, 10_000)
			for id: int in cmd.unit_ids:
				var e = w.get_entity(id)
				if e != null and e.alive and e.evo_xp != null:
					for stat: String in ["hits", "kills", "battles", "damage_dealt", "damage_taken", "heals_done"]:
						e.evo_xp.set(stat, int(e.evo_xp.get(stat)) + n)
			return true
	return false
