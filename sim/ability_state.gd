## Per-unit ability runtime: mana, cooldowns, learned ranks, buffs, the cast
## in progress. Lives on Entity.ability_state; created lazily by abilities.gd
## for casters, heroes, and anything that gets a buff. Integer-only.
extends RefCounted

## A timed (or aura / toggle held) modifier on a unit.
class Buff:
	## "<ability>#<effect index>": one key per effect, which is what stacking
	## rules compare (same key = same buff).
	var key: String
	var ability_id: String
	## Effect type: stat_mod | dot | hot | stun | root | ground_flyer | reveal | stealth.
	var type: String
	var stat: String = ""
	## Percent delta (+40 = 140%) and flat add in milli, already at the caster's level.
	var mul_delta: int = 0
	var add_milli: int = 0
	var dot_milli: int = 0
	## Ticks left; -1 = held by a toggle (removed when toggled off).
	var ticks_left: int = 0
	var source_id: int = -1
	## Ability level that made it (a stronger rank replaces a weaker one).
	var level: int = 1

	func hash_into(h) -> void:
		h.add_str(key)
		h.add_str(type)
		h.add_str(stat)
		h.add_int(mul_delta)
		h.add_int(add_milli)
		h.add_int(dot_milli)
		h.add_int(ticks_left)
		h.add_int(source_id)
		h.add_int(level)


enum CastPhase { NONE, APPROACH, WINDUP, CHANNEL }

## Mana in milli-mana so per-tick regen stays exact.
var mana_milli: int = 0
## Ability id -> ticks until ready.
var cooldowns: Dictionary = {}
## Ability id -> learned rank (unit abilities start at 1, hero ones at 0).
var levels: Dictionary = {}
## Ability ids with autocast switched on.
var autocast: Array[String] = []
## Ability ids of toggles that are on.
var toggled: Array[String] = []
var buffs: Array[Buff] = []
var cast_phase: CastPhase = CastPhase.NONE
var cast_timer: int = 0
## Channel ticks done (effects fire every channel_interval).
var channel_elapsed: int = 0
## Summons: ticks until the unit expires; 0 = permanent.
var life_left: int = 0
## Fractional regen, damage-over-time and heal-over-time carried between ticks (milli).
var hp_acc: int = 0
var dot_acc: int = 0
var hot_acc: int = 0


func level_of(ability_id: String) -> int:
	return int(levels.get(ability_id, 0))


func cooldown_left(ability_id: String) -> int:
	return int(cooldowns.get(ability_id, 0))


func has_buff_type(type: String) -> bool:
	for b in buffs:
		if b.type == type:
			return true
	return false


func hash_into(h) -> void:
	h.add_int(mana_milli)
	for dict: Dictionary in [cooldowns, levels]:
		var keys := dict.keys()
		keys.sort()
		h.add_int(keys.size())
		for k: String in keys:
			h.add_str(k)
			h.add_int(dict[k])
	h.add_int(autocast.size())
	for a in autocast:
		h.add_str(a)
	h.add_int(toggled.size())
	for t in toggled:
		h.add_str(t)
	h.add_int(buffs.size())
	for b in buffs:
		b.hash_into(h)
	h.add_int(cast_phase)
	h.add_int(cast_timer)
	h.add_int(channel_elapsed)
	h.add_int(life_left)
	h.add_int(hp_acc)
	h.add_int(dot_acc)
	h.add_int(hot_acc)
