## Validated, normalised game definitions.
##
## Everything here is already in sim units (ints, ticks, fixed-point), so the
## World never sees raw JSON or floats.
extends RefCounted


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


class BuildingDef:
	var id: String
	var name: String
	## Player-facing text (tooltips, glossary); the sim never reads it.
	var description: String = ""
	var tooltip: String = ""
	var faction: String
	var hp: int
	var armor: int = 0
	## Supply cap this building provides (data field optional, default 0).
	var supply: int = 0
	var tier: int = 1
	var cost: Dictionary = {}
	## 0 = cannot be built by workers (e.g. neutral structures). Ticks with
	## exactly workers_required workers.
	var build_ticks: int = 0
	## Cooperative construction: progress needs workers_required on site;
	## up to workers_max may build, the k-th extra adding build_speedup/k %.
	var workers_required: int = 1
	var workers_max: int = 1
	var build_speedup: int = 0
	## Percent of cost refunded when an unfinished site is cancelled.
	var cancel_refund: int = 75
	var requires: Array[String] = []
	var produces: Array[String] = []
	## Resource id -> amount per minute while finished.
	var income: Dictionary = {}
	## Units that can mutate inside at once (0 = no limit); the rest queue at the door.
	var mutation_slots: int = 0
	## Tunnel entrance settings, or travel_ticks 0 when not a tunnel.
	var tunnel_travel_ticks: int = 0
	var tunnel_capacity: int = 0
	## Fog of war: vision radius and detection radius, fixed-point (data
	## "sight" and "detection"; towers also see as far as they shoot).
	var sight: int = 0
	var detection: int = 0

	## Mercenary tavern: hire radius (fixed-point, 0 = not a tavern) and how
	## many mercenaries one player may hire here per game.
	var tavern_radius: int = 0
	## Race placement rules (sim/placement_rules.gd): must stand within
	## place_gap (edge to edge, fixed) of an own finished building whose id or
	## tag is in place_near; place_dig needs diggable ground.
	var place_near: Array[String] = []
	var place_gap: int = 0
	var place_dig := false
	## Upgrade in place: the next level's id, and the previous level's id
	## (derived by the loader from the other building's upgrades_to).
	var upgrades_to: String = ""
	## Main bases: the base tier this level gives (1, 2); 0 for other buildings.
	var base_tier: int = 0
	## Main base tier the player needs to build this (1 = any).
	var requires_base_tier: int = 1
	var upgrades_from: String = ""
	var tavern_hires: int = 1

	func is_tavern() -> bool:
		return tavern_radius > 0

	func is_tunnel() -> bool:
		return tunnel_travel_ticks > 0
	## Solid footprint: half width/height, fixed-point. radius is the larger
	## half side (spacing and visuals).
	var half_extents := Vector2i(2000, 2000)

	## Build rate in percent of the base rate with `active` workers on site:
	## 0 below workers_required, then +speedup, +speedup/2, +speedup/3, ...
	func build_rate_percent(active: int) -> int:
		if active < workers_required:
			return 0
		var rate := 100
		for k in range(1, mini(active, workers_max) - workers_required + 1):
			rate += build_speedup / k
		return rate
	var radius: int
	var blocks_pathing := true
	var tags: Array[String] = []
	## One of ARMOR_TYPES.
	var armor_type: String = "structure"
	## One of BUILDING_ROLES ("" when data has none): what the building is for
	## (docs/BUILDINGS.md), e.g. for grouping the build menu.
	var role: String = ""
	## A race's main base, T1 or T2 hall (data "is_main_base"; win_conditions.gd).
	var is_main_base := false
	## What it does, in one plain clause, where the derived purpose sentence
	## (client building_purpose.gd) has nothing to say (data "purpose").
	var purpose: String = ""
	## Place in the race's roster (data "slot": house, feeder, healer, melee_tank,
	## ...) and, where a race has two candidates for one build-menu slot,
	## which one takes it (data "slot_hint"; client build_slots.gd).
	var slot: String = ""
	var slot_hint: String = ""
	## Per-building cancel_rules override (sim/cancel_rules.gd); {} = the race's.
	var cancel_rules: Dictionary = {}
	## Defensive buildings (towers, traps): the attack profile, or null.
	## Fights in place once finished; never moves.
	var weapon: UnitDef = null
	## Mercenary camp (data "mercenary"; sim/neutral.gd): hire radius
	## (fixed-point) and offers [{unit, cost, stock, restock_ticks}], or none.
	var merc_radius: int = 0
	var merc_offers: Array[Dictionary] = []

	func is_mercenary() -> bool:
		return not merc_offers.is_empty()

	## Neutral obstacles, caches and spawner structures (data "destructible";
	## sim/neutral.gd). Caches set collision.blocks_pathing false (walk over).
	## dest_loot: loot table or matcher rolled where it falls ("" = none).
	var destructible := false
	var dest_respawn_ticks: int = 0
	var dest_xp: int = 0
	var dest_bounty: Dictionary = {}
	var dest_loot: String = ""
	## {unit, count, interval_ticks, max_alive}, or empty.
	var spawner: Dictionary = {}

	func has_tag(tag: String) -> bool:
		return tags.has(tag)

	## Workers return gathered resources here (hive, nest).
	func is_dropoff() -> bool:
		return tags.has(TAG_DROPOFF)


class MutationDef:
	var id: String
	## Flavour text for tooltips (tech map); no sim effect.
	var description: String = ""
	## A unit type, or ANY_UNIT for infusions and ascensions (any non-worker
	## fighter of the building's faction may enter).
	var from_unit: String
	var building: String
	## "" for an infusion (the unit keeps its type); for an ascension the
	## super form's default unit (the variant is picked on entry).
	var to_unit: String
	## Resource id -> amount, e.g. {"food": 50, "minerals": 25}.
	var cost: Dictionary = {}
	var ticks: int
	## Tier of the mutation (default: the target unit's tier). The plain
	## right-click mutation in a building is its lowest tier one.
	var tier: int = 1
	## Building ids the player must own finished (e.g. a T3 gate).
	var requires: Array[String] = []
	## Research ids the player must have completed (World.complete_research).
	var requires_research: Array[String] = []
	## Main base tier the player needs for this mutation (1 = any).
	var requires_base_tier: int = 1
	## Highest level among the player's heroes must reach this (0 = none).
	var requires_hero_level: int = 0
	## "day" | "night" | "" (any time): when the building accepts the unit.
	var time_of_day: String = ""
	## The new unit keeps the old one's HP ratio (false = comes out at full HP).
	var keep_hp_pct := true
	## Extra trait ids this step grants on top of the building's traits.
	var traits: Array[String] = []
	## MUTATION_TYPE (data/mutations), MUTATION_INFUSE (synthesised per
	## building with traits) or MUTATION_ASCEND (synthesised per super form).
	var kind: int = MUTATION_TYPE
	## Ascensions: the SuperFormDef id.
	var super_form: String = ""
	## Combat experience the unit must have earned (null = none), and the
	## percent of its experience the step uses up.
	var experience: ExpReq = null
	var consume_pct: int = 100
	## Rung on a same-building ladder (Soldier I -> II -> III), display only (0 = none).
	var rank: int = 0
	## What enters: [{"match": unit id or tag (worker, fighter, ranged, melee,
	## any data tag), "count": n}], 1-3 units in all (sim/mutation_inputs.gd).
	## Default: one from_unit. More than one unit = a fusion.
	var inputs: Array[Dictionary] = []
	## What comes out: [{"unit": id, "count": n}]; default one to_unit.
	var outputs: Array[Dictionary] = []
	## How fused units' evolution records combine: "warrior" (the most
	## evolved fighter's), "max" (best of each) or "sum".
	var combine: String = "warrior"
	## Ticks a partial fusion waits for its other inputs (0 = until cancelled).
	var input_timeout: int = 0

	func input_count() -> int:
		var n := 0
		for i: Dictionary in inputs:
			n += int(i["count"])
		return n

	func is_fusion() -> bool:
		return input_count() > 1

	func is_any_source() -> bool:
		return from_unit == ANY_UNIT

	## The unit a `from_type` comes out as ("" infusion = itself).
	func result_for(from_type: String) -> String:
		return from_type if to_unit.is_empty() else to_unit


## Combat experience an evolution step asks of the unit (0 = no need).
## time_alive in ticks; the rest are counts or HP.
class ExpReq:
	var hits: int = 0
	var kills: int = 0
	var battles: int = 0
	var damage_dealt: int = 0
	var damage_taken: int = 0
	var heals_done: int = 0
	var time_alive: int = 0

	func need(stat: String) -> int:
		return int(get(stat))

	func is_zero() -> bool:
		return hits == 0 and kills == 0 and battles == 0 and damage_dealt == 0 and damage_taken == 0 \
			and heals_done == 0 and time_alive == 0


## Flat stats an evolution trait, aspect, set bonus or combo adds (per rank or
## point), already in sim units. Applied through Heroes.stats, the same
## derived-stat path hero levels and items use.
class StatBlock:
	var hp: int = 0
	var armor: int = 0
	var damage: int = 0
	var attack_speed_pct: int = 0
	## Fixed-point units per tick.
	var speed: int = 0
	## Milli-hp per tick.
	var hp_regen_milli: int = 0
	## Visual size in percent added (client scales the model; collision unchanged).
	var scale_pct: int = 0

	func add(o: StatBlock, times: int = 1) -> void:
		hp += o.hp * times
		armor += o.armor * times
		damage += o.damage * times
		attack_speed_pct += o.attack_speed_pct * times
		speed += o.speed * times
		hp_regen_milli += o.hp_regen_milli * times
		scale_pct += o.scale_pct * times

	func is_zero() -> bool:
		return hp == 0 and armor == 0 and damage == 0 and attack_speed_pct == 0 and speed == 0 \
			and hp_regen_milli == 0 and scale_pct == 0


## Something a mutation building gives every unit that comes out of it
## (data/evolution/traits.json). Revisits rank it up to max_rank.
class TraitDef:
	var id: String
	var name: String
	var description: String = ""
	var icon: String = ""
	var building: String
	var max_rank: int = 1
	## Infusion price and time for this trait (a building's infusion sums the
	## costs of its traits and takes the longest time).
	var cost: Dictionary = {}
	var ticks: int = 0
	var stats := StatBlock.new()
	var abilities: Array[String] = []
	var tags: Array[String] = []
	## Experience for rank 1; rank r asks r times this.
	var experience: ExpReq = null


## An element (data/evolution/aspects.json). A building offers one or two
## (a fork: the player picks); each visit adds a point. The aspect with most
## points is the unit's element for the element matrix, its name and colour.
class AspectDef:
	var id: String
	var name: String
	## Variant name prefix: "Fire" -> "Fire Beetle".
	var adjective: String = ""
	var description: String = ""
	var icon: String = ""
	var color: String = "#ffffff"
	var material: String = ""
	var vfx: String = ""
	## Buildings that offer this aspect.
	var buildings: Array[String] = []
	var stats := StatBlock.new()
	## Abilities granted while the unit holds at least one point.
	var abilities: Array[String] = []
	## Damage type -> percent taken (Metal resists pierce); "dot" scales
	## damage over time.
	var resist: Dictionary = {}


## Two aspects together (data/evolution/combos.json): a hybrid name and
## softer element matchups.
class ComboDef:
	var id: String
	var name: String
	var description: String = ""
	var icon: String = ""
	var color: String = "#ffffff"
	var vfx: String = ""
	var aspects: Array[String] = []
	var stats := StatBlock.new()
	var abilities: Array[String] = []
	## Attacker element -> percent this hybrid takes (overrides the matrix).
	var takes: Dictionary = {}
	## Target element -> percent this hybrid deals (overrides the matrix).
	var deals: Dictionary = {}


## A named special when one element hits another (element_matrix.json hooks).
class ElementHookDef:
	var id: String
	var attacker: String
	var target: String
	## Buffs from these aspects' abilities are removed from the target.
	var cleanse: Array[String] = []
	## The target's abilities of these aspects go on cooldown for lock_ticks.
	var lock: Array[String] = []
	var lock_ticks: int = 0
	## Ability whose effects land on the target (e.g. armor melt), or "".
	var apply_ability: String = ""
	var vfx: String = ""


## Reached by visiting `distinct` different mutation buildings.
class SetBonusDef:
	var id: String
	var name: String
	var description: String = ""
	var icon: String = ""
	var faction: String
	## Species ids it applies to; empty = all of the faction.
	var species: Array[String] = []
	var distinct: int = 0
	## Form label shown with the unit name ("Elite", "Apex").
	var form: String = ""
	var stats := StatBlock.new()
	var abilities: Array[String] = []


## The end of the tree: a unit that has visited every mutation building of
## its faction (and holds the required aspects) ascends at `building`.
class SuperFormDef:
	var id: String
	var name: String
	var description: String = ""
	var icon: String = ""
	var faction: String
	var species: Array[String] = []
	var building: String
	var cost: Dictionary = {}
	var ticks: int = 0
	## Most super units a player may have at once (alive or ascending).
	var cap: int = 1
	## Default super unit; variants are tried first, in data order.
	var unit: String
	## [{"unit": id, "aspect": dominant aspect id or "", "last_building": [ids]}]
	var variants: Array[Dictionary] = []
	var all_buildings := true
	var aspects: Array[String] = []
	var experience: ExpReq = null

	func units() -> Array[String]:
		var out: Array[String] = [unit]
		for v: Dictionary in variants:
			if not out.has(v["unit"]):
				out.append(v["unit"])
		return out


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


## Anti-sustain rules for every heal (data/healing/healing_rules.json).
## Defaults mirror the shipped file so tests without it behave the same.
class HealingRules:
	## Each 100 HP a unit is healed makes further healing on it this much
	## weaker (percent, milli), capped at fatigue_max_pct; recovers over time.
	var fatigue_per_100hp_milli: int = 15000
	var fatigue_max_pct: int = 60
	var fatigue_decay_milli_per_tick: int = 500
	## A unit damaged within this many ticks heals at recent_damage_pct.
	var recent_damage_ticks: int = 40
	var recent_damage_pct: int = 70


## What a player starts a match with. Read from the faction file's "start".
class FactionDef:
	var id: String
	var name: String
	var worker: String
	var start_resources: Dictionary = {}
	var start_buildings: Array[String] = []
	## [{"id": unit_id, "count": n}, ...]
	var start_units: Array[Dictionary] = []
	## Heroes a player of this faction may own at once (alive or dead).
	var max_heroes: int = 1
	## Refunds on cancel / demolish (data "cancel_rules"; sim/cancel_rules.gd).
	var cancel_rules: Dictionary = {}
	## Building tier needed for each hero slot (index = heroes already owned).
	var hero_tiers: Array[int] = [1, 2, 3]


const ATTACK_MELEE := 0
const ATTACK_RANGED := 1
## Same enums as schema/common.schema.json.
const DAMAGE_TYPES: Array[String] = ["pierce", "chitin", "acid", "poison", "bite"]
const ARMOR_TYPES: Array[String] = ["light", "medium", "armored", "hero", "structure", "fortified"]
## Same enum as schema/building.schema.json "role".
const BUILDING_ROLES: Array[String] = ["base", "supply", "economy", "mutation", "upgrade", "defense", "utility"]

## MutationDef.kind values and the any-unit source marker.
const MUTATION_TYPE := 0
const MUTATION_INFUSE := 1
const MUTATION_ASCEND := 2
const ANY_UNIT := "*"
const INFUSE_PREFIX := "infuse_"
const ASCEND_PREFIX := "ascend_"
## Unit tag on super forms (cannot infuse or ascend again).
const TAG_SUPER := "super"
## The element ring's members; aspects outside it have no matrix row.
const ELEMENTS: Array[String] = ["fire", "water", "earth", "metal"]

## Building tag that marks a resource drop-off (hive, nest).
const TAG_DROPOFF := "dropoff"
## Unit tag for gatherers / mutation material.
const TAG_WORKER := "worker"
## Unit tag: may construct buildings of its faction.
const TAG_BUILDER := "builder"
## Unit tag: may dig tunnel entrances.
const TAG_DIGGER := "digger"
## Unit tag: may burrow.
const TAG_BURROW := "burrow"
## Building tag: cannot be targeted or damaged (map structures such as
## neutral tunnel entrances).
const TAG_INVULNERABLE := "invulnerable"
## Unit tag set on heroes (added by the loader).
const TAG_HERO := "hero"
## Unit tag on hero form units (hybrid evolutions; not trainable).
const TAG_HERO_FORM := "hero_form"
## Building tag: heroes are trained and revived here.
const TAG_ALTAR := "altar"

var units: Dictionary = {}       # id -> UnitDef
var buildings: Dictionary = {}   # id -> BuildingDef
var mutations: Dictionary = {}   # id -> MutationDef
## Evolution (data/evolution): traits, aspects, combos, set bonuses, super
## forms and the element matrix (attacker -> target -> percent).
var traits: Dictionary = {}       # id -> TraitDef
var aspects: Dictionary = {}      # id -> AspectDef
var combos: Dictionary = {}       # id -> ComboDef
var set_bonuses: Dictionary = {}  # id -> SetBonusDef
var super_forms: Dictionary = {}  # id -> SuperFormDef
var element_matrix: Dictionary = {}
var element_hooks: Array[ElementHookDef] = []
## Synthesised steps that are not type mutations: infusions ("infuse_<building>")
## and ascensions ("ascend_<super form>"). Kept apart so code that walks
## data.mutations only ever sees unit -> unit rules.
var evo_steps: Dictionary = {}    # id -> MutationDef
var factions: Dictionary = {}    # id -> FactionDef
var abilities: Dictionary = {}   # id -> AbilityDef
var heroes: Dictionary = {}      # id -> HeroDef (each also in units)
var pickups: Dictionary = {}     # id -> LootDefs.PickupDef (sim/loot_defs.gd)
var loot_tables: Dictionary = {} # id -> LootDefs.LootTableDef
var healing := HealingRules.new()
## Content id -> Array of species ids whose "add" list holds it. Anything in
## here is excluded from the base faction (schema rule).
var species_only: Dictionary = {}
var species: Dictionary = {}      # id -> faction id
## Content id -> Array of species ids whose "remove" list drops it (Red Ants
## lose the Venom Nest and Spitter, for example).
var species_removed: Dictionary = {}
## World clock settings in seconds (data/rules/rules.json "day_night").
## Empty = no rules file: the clock is off (always day).
var day_night: Dictionary = {}
## Surround / isolate constants (data/rules/rules.json "encircle").
var encircle: Dictionary = {}
## damage_type -> armor_type -> percent (data/combat/damage_table.json).
## Missing pairs (or no table at all) mean 100%.
var damage_table: Dictionary = {}
## Neutral raid schedule and wave table (data/neutral/raids, sim/raids.gd), raw.
var raid_rules: Dictionary = {}
## Burning zone rules by id (data/zones, sim/ignition.gd), raw data dictionaries.
var burn_zones: Dictionary = {}
## Research lines by id (data/upgrades, sim/research.gd), raw data dictionaries.
var upgrades: Dictionary = {}
## Load/validation problems. A non-empty list means the data must not be used.
var errors: Array[String] = []
## Files skipped because their type is not simulated yet (maps, ...).
var skipped: Array[String] = []


func is_valid() -> bool:
	return errors.is_empty()


## Attack profile of a unit or building type (a building's weapon), or null.
## Units tagged invulnerable (summoned ground effects such as pools and web
## traps) cannot be targeted or damaged by enemies.
func is_invulnerable_unit(type_id: String) -> bool:
	var u: UnitDef = units.get(type_id)
	return u != null and u.has_tag(TAG_INVULNERABLE)


func attack_def(type_id: String) -> UnitDef:
	var u: UnitDef = units.get(type_id)
	if u != null:
		return u
	var b: BuildingDef = buildings.get(type_id)
	return b.weapon if b != null else null


## False for content another species owns, or that this species removes.
## species_id "" is the base faction.
func available_to_species(content_id: String, species_id: String) -> bool:
	if species_only.has(content_id) and not (species_only[content_id] as Array).has(species_id):
		return false
	return not (species_removed.has(content_id) and (species_removed[content_id] as Array).has(species_id))


## Percent damage `damage_type` does to `armor_type` (100 = full).
func damage_percent(damage_type: String, armor_type: String) -> int:
	return (damage_table.get(damage_type, {}) as Dictionary).get(armor_type, 100)


## Buildings a unit can construct, by tier then id (command card order).
## Tunnel entrances are dug by diggers, so they are listed for diggers only.
func buildable_by(unit_id: String, species_id: String = "") -> Array[BuildingDef]:
	var u: UnitDef = units.get(unit_id)
	var out: Array[BuildingDef] = []
	if u == null:
		return out
	for b: BuildingDef in buildings.values():
		if b.faction != u.faction or b.build_ticks <= 0:
			continue
		# In-place upgrades (main base T2, termite cathedral levels) come from
		# the building's own card, never from a worker's build menu.
		if not b.upgrades_from.is_empty():
			continue
		if not available_to_species(b.id, species_id):
			continue
		if b.is_tunnel() and u.has_tag(TAG_DIGGER) or not b.is_tunnel() and u.has_tag(TAG_BUILDER):
			out.append(b)
	out.sort_custom(func(a: BuildingDef, b: BuildingDef) -> bool:
		return a.tier < b.tier or (a.tier == b.tier and a.id < b.id))
	return out


## A type mutation or a synthesised evolution step by id, or null.
func any_mutation(id: String) -> MutationDef:
	var m: MutationDef = mutations.get(id)
	return m if m != null else evo_steps.get(id)


## Traits a building grants, by id.
func traits_of_building(building_id: String) -> Array[TraitDef]:
	var out: Array[TraitDef] = []
	for t: TraitDef in traits.values():
		if t.building == building_id:
			out.append(t)
	out.sort_custom(func(a: TraitDef, b: TraitDef) -> bool: return a.id < b.id)
	return out


## Aspects a building offers, by id (two = a fork).
func aspects_of_building(building_id: String) -> Array[String]:
	var out: Array[String] = []
	for a: AspectDef in aspects.values():
		if a.buildings.has(building_id):
			out.append(a.id)
	out.sort()
	return out


## Mutation buildings of a faction/species that grant traits, by id: the
## set a super form asks a unit to have visited.
func evolution_buildings(faction: String, species_id: String = "") -> Array[String]:
	var out: Array[String] = []
	for t: TraitDef in traits.values():
		var b: BuildingDef = buildings.get(t.building)
		if b != null and b.faction == faction and available_to_species(b.id, species_id) and not out.has(b.id):
			out.append(b.id)
	out.sort()
	return out


## The super form for a faction/species, or null.
func super_form_for(faction: String, species_id: String = "") -> SuperFormDef:
	var keys := super_forms.keys()
	keys.sort()
	for k: String in keys:
		var f: SuperFormDef = super_forms[k]
		if f.faction == faction and (f.species.is_empty() or f.species.has(species_id)):
			return f
	return null


## Percent damage an `attacker` element deals to a `target` element (100 =
## neutral; "" on either side = no element).
func element_percent(attacker: String, target: String) -> int:
	if attacker.is_empty() or target.is_empty():
		return 100
	return (element_matrix.get(attacker, {}) as Dictionary).get(target, 100)


## Mutations a building offers, sorted by id so lookups are deterministic.
func mutations_for_building(building_id: String) -> Array[MutationDef]:
	var out: Array[MutationDef] = []
	for m: MutationDef in mutations.values():
		if m.building == building_id:
			out.append(m)
	out.sort_custom(func(a: MutationDef, b: MutationDef) -> bool: return a.id < b.id)
	return out


## The default mutation for `unit_id` in `building_id` (right-click): the
## lowest tier one, then the lowest id. Others are picked by id.
func find_mutation(unit_id: String, building_id: String) -> MutationDef:
	var best: MutationDef = null
	for m in mutations_for_building(building_id):
		if m.from_unit == unit_id and (best == null or m.tier < best.tier):
			best = m
	return best


## The infusion a building offers (keep the type, gain its traits), or null.
func infusion_at(building_id: String) -> MutationDef:
	return evo_steps.get(INFUSE_PREFIX + building_id)
