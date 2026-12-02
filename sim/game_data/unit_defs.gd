## Unit and hero definitions, re-exported as GameData.UnitDef and
## GameData.HeroDef (moved out of game_data.gd for the 300-line rule).
extends RefCounted

const DataConsts = preload("data_consts.gd")
const ATTACK_MELEE = DataConsts.ATTACK_MELEE
const ATTACK_RANGED = DataConsts.ATTACK_RANGED


class UnitDef:
	var id: String
	## Display name; falls back to the id.
	var name: String
	## Player-facing text (tooltips, glossary); the sim never reads it.
	var description: String = ""
	var tooltip: String = ""
	var faction: String
	var hp: int
	var armor: int = 0
	## Supply this unit uses (data field optional, default 1).
	var supply: int = 1
	## 0 when the unit has no attack.
	var attack_damage: int = 0
	## ATTACK_MELEE or ATTACK_RANGED.
	var attack_kind: int = ATTACK_MELEE
	## Fixed-point, edge to edge (both radii are added).
	var attack_range: int = 0
	## Fixed-point, edge to edge: ranged units cannot fire at anything closer.
	var attack_min_range: int = 0
	## Ticks from one attack start to the next.
	var attack_cooldown_ticks: int = 0
	## Ticks from attack start to the strike (melee) or launch (ranged).
	var attack_windup_ticks: int = 0
	## Fixed-point units per tick (ranged only).
	var projectile_speed: int = 0
	## Homing projectiles follow the target; ballistic ones fly to where it stood.
	var projectile_homing := true
	## "homing" (follows the target), "direct" (straight at where it stood) or
	## "ballistic" (a lobbed shell that lands on the ground point it was aimed
	## at, drawn as an arc arc_height high). Derived from homing when absent.
	var trajectory: String = "homing"
	## Fixed-point peak height of a ballistic arc (client visual only).
	var arc_height: int = 0
	## Fixed-point; 0 = single target.
	var splash_radius: int = 0
	## Splash damage at the edge of the circle in percent: full damage in the
	## inner half, then falling linearly to this at the edge (100 = no falloff).
	var splash_edge_pct: int = 100
	## One of DAMAGE_TYPES.
	var damage_type: String = "bite"
	## Target tag -> percent multiplier.
	var bonus_vs: Dictionary = {}
	## One of ARMOR_TYPES.
	var armor_type: String = "medium"
	## Fixed-point distance at which idle / attack-moving units notice enemies.
	## Also the unit's vision radius for fog of war (data "sight").
	var acquire_range: int = 0
	## Day/night bias: {"day": {stat: pct}, "night": {stat: pct}} with stats
	## damage, armor, speed, regen (percent deltas). Empty = no bias.
	var circadian: Dictionary = {}
	## Fixed-point sight by phase, or -1 to use acquire_range.
	var vision_day: int = -1
	var vision_night: int = -1
	## Neutral creeps: "day" / "night" phase they sleep through, or "".
	var sleeps_at: String = ""
	## Fixed-point radius in which it detects stealthed and burrowed enemies
	## (data "detection"; 0 = not a detector).
	var detection: int = 0
	## Layers the attack can hit ("ground", "air"); data default is ground only.
	var attack_targets: Array[String] = ["ground"]
	## True for flying units ("movement": "air").
	var air := false
	## Fixed-point render/height hint for air units.
	var flight_height: int = 0
	## Fixed-point units per tick.
	var speed: int
	## Fixed-point units per tick^2 (speeding up and braking).
	var acceleration: int = 1
	## Angle units (Fixed.ANGLE_FULL per turn) per tick.
	var turn_rate: int = 1
	## Follow orders: near its slot, move no faster than the target (sim/follow.gd).
	var follow_match_speed := false
	## Collision (see collision_def.gd): fixed-point radius, mass x100,
	## CollisionDef layer, and whether others may push it.
	var radius: int
	var mass: int = 100
	var layer: int = 0
	var can_be_pushed := true
	var blocks_pathing := false
	var tags: Array[String] = []
	var cost: Dictionary = {}
	var build_ticks: int
	## Resource taken per trip; 0 means the unit cannot gather.
	var gather_amount: int = 0
	var gather_ticks: int = 0
	## Resource ids this unit may gather; empty means any.
	var gather_resources: Array[String] = []
	var tier: int = 1
	## Level for hero XP falloff (data "level", default = tier); creeps set it.
	var level: int = 1
	## Mana pool and regen in milli-mana per tick (abilities.gd keeps mana in milli).
	var mana: int = 0
	var mana_regen_milli: int = 0
	## HP regen in milli-hp per tick.
	var hp_regen_milli: int = 0
	## Ability ids (unit abilities are always known at level 1; heroes learn theirs).
	var abilities: Array[String] = []
	## XP a hero earns for killing this unit; -1 = derive from tier (HeroDef rules).
	var xp_bounty: int = -1
	## Percent of a taunt's duration ignored; -1 = default (heroes and
	## bosses 50, others 0). See sim/effects/taunt.gd.
	var taunt_resist: int = -1
	## Percent added to the encircle threshold; -1 = default (heroes and
	## bosses: rules hero_resist_percent, others 0). See sim/encircle.gd.
	var encircle_resist: int = -1
	## Neutral creeps (data "creep"; sim/neutral.gd): size class and the
	## resources paid to the killer's owner. Drops come from sim/loot.gd
	## tables (creep_<size> tags, docs/LOOT.md); sleeps_at is above.
	var creep_size: String = ""
	var creep_bounty: Dictionary = {}
	## Ability fired at the creep's position when it dies ("" = none).
	var death_ability: String = ""
	## Threat class (bug, plant, fungus, swamp, soil, predator, parasite,
	## hazard), boss flag, and life in ticks for hazards that leave (0 = stays).
	var threat_class: String = ""
	var boss := false
	var creep_life_ticks: int = 0
	## The mana pool is energy (workers): it only refills while the unit is idle.
	var energy := false
	## Idle non-fighters flee when hit instead of fighting back (defender.gd).
	var worker_flees := false
	## Optional UI class override: "melee", "ranged" or "magic" (unit_class_badge.gd).
	var combat_class := ""
	## Ground zone rules (sim/ignition.gd): {flammable, burn_zone, extinguishes}.
	var zone: Dictionary = {}
	## Its attacks set flammable zones on fire where they land.
	var ignites := false
	## Pupa stage (data "metamorphosis", sim/metamorphosis.gd): after
	## pupa_ticks it becomes pupa_into; a cancel turns it back into
	## pupa_cancel_to and refunds its cost. "" = not a pupa.
	var pupa_into: String = ""
	var pupa_ticks: int = 0
	var pupa_cancel_to: String = ""

	func has_tag(tag: String) -> bool:
		return tags.has(tag)

	func can_target_air() -> bool:
		return attack_damage > 0 and attack_targets.has("air")

	func can_target_ground() -> bool:
		return attack_damage > 0 and attack_targets.has("ground")

	func is_ranged() -> bool:
		return attack_kind == ATTACK_RANGED

	func can_gather(resource_id: String) -> bool:
		return gather_amount > 0 and (gather_resources.is_empty() or gather_resources.has(resource_id))


## Hero progression. The hero itself is also a UnitDef (same id, tag "hero")
## built from base_stats, so training, combat, selection and models treat it
## like any unit; this holds what only heroes have.
class HeroDef:
	var id: String
	var faction: String
	## Hired at a neutral tavern by any faction (data "mercenary").
	var mercenary := false
	## An allied bug of another kin serving the faction (data "allied", text only).
	var allied := false
	## Element (fire / water / earth / metal) and time (diurnal / nocturnal),
	## from data "affinity"; "" when absent.
	var element: String = ""
	var time_affinity: String = ""
	## 3 regular abilities then the ultimate.
	var abilities: Array[String] = []
	var aura: String = ""
	## Hero house badge (data hero_role: eco, tank, fighter, assassin, support,
	## caster, summoner, builder) and its one line; derived from the primary
	## attribute when the data has none.
	var role: String = ""
	var role_text: String = ""
	var max_level: int = 6
	## Hero level needed for the ultimate; regular ability rank n needs 1 + step * (n - 1).
	var ultimate_level: int = 6
	var ability_level_step: int = 2
	## Growth per level above 1 (hp, mana whole; armor, dmg in milli).
	var hp_per_level: int = 0
	var mana_per_level: int = 0
	var dmg_per_level_milli: int = 0
	var armor_per_level_milli: int = 0
	var speed_per_level: int = 0
	## WC3-style attributes: "str" | "agi" | "int" -> milli-points at level 1
	## and per level. Empty = a hero without attributes (stats from base_stats
	## and per_level only). `primary` also adds damage.
	var primary: String = ""
	var attr_base_milli: Dictionary = {}
	var attr_per_level_milli: Dictionary = {}
	## What one attribute point gives (data "attribute_rules", WC3 defaults).
	var hp_per_str: int = 25
	var hp_regen_per_str_milli: int = 50
	var armor_per_agi_milli: int = 300
	var attack_speed_per_agi_milli: int = 1000
	var mana_per_int: int = 15
	var mana_regen_per_int_milli: int = 50
	var damage_per_primary_milli: int = 1000
	## Hybrid forms by level (WC3 hero evolution), ascending:
	## {"level", "id" (its own UnitDef: model, size, speed, attack), "name",
	##  "attr_bonus_milli" (str/agi/int while in this form, not cumulative),
	##  "abilities" (granted on reaching it; kept for good)}.
	var forms: Array[Dictionary] = []
	## Level unlocks, ascending: {"level", "kind", "name", "description", ...}
	## kind ability:        "ability" granted for good (egg commands, passives)
	## kind choice:         "options" [a, b]: the player picks one, free, for good
	## kind aura_radius:    "radius_bonus" (fixed-point) on the hero's aura
	## kind mutation_speed: "percent" faster mutations in own buildings within "radius"
	## kind item_slot:      one more item slot (for the item system)
	## kind revive:         "cost_percent" / "time_percent" added to revive cost and time
	var unlocks: Array[Dictionary] = []
	## Total XP needed for level i + 2 (index 0 = level 2).
	var xp_table: Array[int] = []
	## Fixed-point radius in which heroes share kill XP.
	var xp_radius: int = 0
	var xp_unit_base: int = 10
	var xp_unit_per_tier: int = 15
	var xp_hero_per_level: int = 100
	## Neutral creep kills give this percent of the normal XP.
	var xp_creep_pct: int = 100
	## Level-difference scaling: XP drops this percent per level the hero is
	## above the victim, down to xp_min_pct (so maxed heroes cannot farm creeps).
	var xp_falloff_pct: int = 0
	var xp_min_pct: int = 100
	## Revive at an altar: percent of the hero cost and time, growing per level.
	var revive_cost_pct: int = 40
	var revive_cost_per_level_pct: int = 10
	var revive_ticks: int = 0
	var revive_per_level_ticks: int = 0

	## Everything level and attributes add at `level`, as whole numbers:
	## {"str", "agi", "int", "hp", "mana", "damage", "armor", "attack_speed_pct",
	##  "hp_regen_milli", "mana_regen_milli" (per second)}. The single source
	## for hero growth: the loader bakes level 1 into the hero's UnitDef and
	## heroes.gd adds derived(level) - derived(1) on top.
	func derived(level: int, bonus_milli: Dictionary = {}) -> Dictionary:
		var lv := level - 1
		var pts := {}
		for a in ["str", "agi", "int"]:
			pts[a] = (int(attr_base_milli.get(a, 0)) + int(attr_per_level_milli.get(a, 0)) * lv
				+ int(bonus_milli.get(a, 0))) / 1000
		var primary_pts: int = pts.get(primary, 0)
		return {"str": pts["str"], "agi": pts["agi"], "int": pts["int"],
			"hp": hp_per_level * lv + hp_per_str * pts["str"],
			"mana": mana_per_level * lv + mana_per_int * pts["int"],
			"damage": (dmg_per_level_milli * lv + damage_per_primary_milli * primary_pts) / 1000,
			"armor": (armor_per_level_milli * lv + armor_per_agi_milli * pts["agi"]) / 1000,
			"attack_speed_pct": attack_speed_per_agi_milli * pts["agi"] / 1000,
			"hp_regen_milli": hp_regen_per_str_milli * pts["str"],
			"mana_regen_milli": mana_regen_per_int_milli * pts["int"]}

	func xp_for_level(level: int) -> int:
		if level <= 1:
			return 0
		var i := mini(level - 2, xp_table.size() - 1)
		return xp_table[i] if i >= 0 else 0
