## On-kill passives: `trigger: "on_kill"` fires on the killer of every unit
## that died this tick (its effects aim at the killer, "affects": "self").
## A buff that should stack per kill, not per hit (termite Bloodlust), uses
## this instead of on_attack.
extends RefCounted

const Entity = preload("../entity.gd")


## Walks this tick's "died" events from `from` on; `abilities` is the sim's
## ability system (sim/abilities.gd).
static func fire(abilities, world, from: int) -> void:
	for i in range(from, world.events.size()):
		var ev: Dictionary = world.events[i]
		if ev["type"] != "died" or ev["kind"] != Entity.Kind.UNIT:
			continue
		var killer: Entity = world._by_id.get(int(ev.get("killer", -1)))
		if killer == null or not killer.alive or not killer.is_unit() or killer.ability_state == null:
			continue
		for ab: String in abilities.abilities_of(killer):
			var a = abilities.def(ab)
			if a != null and a.is_passive() and a.trigger == "on_kill" and abilities.level_of(killer, ab) > 0:
				abilities._apply_effects(killer, a, abilities.level_of(killer, ab), null, killer.position, false)
