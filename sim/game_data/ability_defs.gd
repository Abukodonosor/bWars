## Ability and effect definitions, re-exported as GameData.AbilityDef and
## GameData.EffectDef (moved out of game_data.gd for the 300-line rule).
extends RefCounted


## One effect of an ability, normalised to sim units. Level scaling: a value
## at ability level L is base + per_level * (L - 1).
class EffectDef:
	var type: String
	## Who it hits: "enemy" | "ally" | "self" | "any".
	var affects: String = "enemy"
	var amount: int = 0
	var amount_per_level: int = 0
	var duration_ticks: int = 0
	var duration_per_level_ticks: int = 0
	## stat_mod: "damage" | "armor" | "speed" | "attack_speed" | "hp_regen" | "mana_regen".
	var stat: String = ""
	## Multiplier in percent (100 = unchanged).
	var mul_pct: int = 100
	var mul_per_level_pct: int = 0
	## Flat add in milli (armor 1 = 1000, regen 1 hp/s = 1000).
	var add_milli: int = 0
	var add_per_level_milli: int = 0
	## dot: damage per tick in milli-hp; hot / heal_zone: healing per tick in milli-hp.
	var dps_milli_per_tick: int = 0
	var dps_per_level_milli_per_tick: int = 0
	## summon / spawn_eggs
	var unit: String = ""
	var count: int = 0
	var count_per_level: int = 0
	## spawn_eggs: hatch delay; summon: life time (0 = permanent).
	var delay_ticks: int = 0
	var life_ticks: int = 0
	## knockback: fixed-point distance.
	var distance: int = 0
	## Same buff from the same ability refreshes unless stacks (up to max_stacks).
	var stacks := false
	var max_stacks: int = 1
	## Effect only applies once the ability has at least this level.
	var min_level: int = 1
	## Re-applied every channel interval while channelling (else once at cast).
	var channel := false
	## Self effects of auras: only while the owner is below this percent of max HP (0 = always).
	var below_hp_pct: int = 0
	## taunt: flee boost length after the taunt (speed at mul_pct), 0 = none.
	var flee_ticks: int = 0
	## barrage: splash radius of each shell (fixed-point) and shell speed
	## (fixed-point per tick); the spread is the ability's radius.
	var splash: int = 0
	var speed: int = 0
	## attach / plague: the raw effect data, read once per cast by their modules.
	var params: Dictionary = {}

	func at(base: int, per_level: int, level: int) -> int:
		return base + per_level * (level - 1)


class AbilityDef:
	var id: String
	var name: String
	## Display text for tooltips.
	var description: String = ""
	var tooltip: String = ""
	## "target" | "aura" | "passive"
	var kind: String
	## kind target: "unit" | "point" | "self".
	var target: String = ""
	var target_filter: Array[String] = []
	var trigger: String = ""
	var toggle := false
	var ultimate := false
	## The client may switch autocast on (WC3 right-click).
	var autocast := false
	## Autocast heals only allies below this percent of max HP.
	var autocast_threshold_pct: int = 75
	## Fire: a cast (and its burns) sets flammable zones on fire (sim/ignition.gd).
	var ignites := false
	## Castable by a unit riding in a carrier (sim/carry.gd).
	var cast_from_carrier := false
	## Fixed command-card key for unit abilities ("" = next free bar key).
	var hotkey: String = ""
	var max_level: int = 1
	var cooldown_ticks: int = 0
	var cooldown_per_level_ticks: int = 0
	var mana: int = 0
	var mana_per_level: int = 0
	## Resource cost per cast (e.g. eggs cost food).
	var cost: Dictionary = {}
	## Fixed-point.
	var range: int = 0
	var radius: int = 0
	## Windup before the effect lands; a new order during it cancels the cast for free.
	var cast_ticks: int = 0
	var channel_ticks: int = 0
	var channel_interval_ticks: int = 0
	var effects: Array[EffectDef] = []

	func is_aura() -> bool:
		return kind == "aura"

	func is_passive() -> bool:
		return kind == "passive"

	func needs_unit() -> bool:
		return kind == "target" and target == "unit"

	func needs_point() -> bool:
		return kind == "target" and target == "point"

	func mana_at(level: int) -> int:
		return maxi(0, mana + mana_per_level * (level - 1))

	func cooldown_at(level: int) -> int:
		return maxi(0, cooldown_ticks + cooldown_per_level_ticks * (level - 1))
