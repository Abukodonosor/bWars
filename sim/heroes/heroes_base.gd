## Heroes, first layer (sim/heroes.gd extends the chain): HeroRecord and
## HeroStats, state, lookups, derived stats and ascension forms.
extends RefCounted

const Fixed = preload("../fixed.gd")
const GameData = preload("../game_data.gd")
const Entity = preload("../entity.gd")


class HeroRecord:
	var player: int
	var type_id: String
	## Live entity id, or -1 while dead.
	var entity_id: int = -1
	var level: int = 1
	var xp: int = 0
	var points: int = 1
	## Ability id -> rank, survives death.
	var learned: Dictionary = {}
	var dead := false
	## Altar reviving this hero (-1 = not reviving) and ticks left.
	var altar_id: int = -1
	var revive_left: int = 0
	## What the revive cost, refunded if the altar dies mid-revive.
	var revive_paid: Dictionary = {}
	## Unlock index -> the option picked for a "choice" unlock.
	var choices: Dictionary = {}

	func hash_into(h) -> void:
		h.add_int(player)
		h.add_str(type_id)
		h.add_int(entity_id)
		h.add_int(level)
		h.add_int(xp)
		h.add_int(points)
		var keys := learned.keys()
		keys.sort()
		for k: String in keys:
			h.add_str(k)
			h.add_int(learned[k])
		h.add_int(1 if dead else 0)
		h.add_int(altar_id)
		h.add_int(revive_left)
		var ck := choices.keys()
		ck.sort()
		for k: int in ck:
			h.add_int(k)
			h.add_str(choices[k])


## Untyped: world.gd preloads this file, so a typed reference would be cyclic.
## Weak so World <-> module is not a reference cycle (RefCounted would leak).
var _world_ref: WeakRef
var world:
	get:
		return _world_ref.get_ref()
var records: Array[HeroRecord] = []
## Mutating unit id -> percent banked toward extra mutation ticks (Royal
## Nursery style unlocks). Kept here so the hash covers it.
var _mutation_acc: Dictionary = {}
## Set while revive spawns the entity, so attach() reuses the record.
var _reviving: HeroRecord = null
## Player -> mercenaries hired so far this game (tavern limit).
var hires: Dictionary = {}

## Client hotkeys for the hero avatar column, by summon order.
const HERO_HOTKEYS: Array[String] = ["F1", "F2", "F3"]


func _init(sim_world) -> void:
	_world_ref = weakref(sim_world)


# --- Queries ---

func is_hero(e: Entity) -> bool:
	return e != null and e.is_unit() and world.data.heroes.has(e.type_id)


func record_of(e: Entity) -> HeroRecord:
	if e == null:
		return null
	for r in records:
		if r.entity_id == e.id:
			return r
	return null


## The player's hero records (alive and dead), in creation order.
func heroes_of(player: int) -> Array[HeroRecord]:
	var out: Array[HeroRecord] = []
	for r in records:
		if r.player == player:
			out.append(r)
	return out


func level_of(e: Entity) -> int:
	var r := record_of(e)
	return r.level if r != null else 1


func def_of(r: HeroRecord) -> GameData.HeroDef:
	return world.data.heroes[r.type_id]


## Highest level a hero can reach: its data, capped by the match options.
func level_cap(h: GameData.HeroDef) -> int:
	return mini(h.max_level, world.rules.hero_max_level)


## XP needed for the next level, or -1 at max level.
func xp_to_next(r: HeroRecord) -> int:
	var h := def_of(r)
	return -1 if r.level >= level_cap(h) else h.xp_for_level(r.level + 1)


## Everything a hero's level and attributes add, in one place. Integer
## math throughout (attributes in milli-points), so every peer derives the
## same numbers. Recomputed on demand; level-ups and form changes therefore
## apply instantly.
class HeroStats:
	## Whole attribute points (str, agi, int) and which one is primary.
	var str_pts: int = 0
	var agi_pts: int = 0
	var int_pts: int = 0
	var primary: String = ""
	var max_hp: int = 0
	var max_mana: int = 0
	## Added to the unit's base attack damage / armor.
	var damage_bonus: int = 0
	var armor_bonus: int = 0
	## Percent added to attack speed (agility).
	var attack_speed_pct: int = 0
	## Milli-hp / milli-mana per tick added to the unit's own regen.
	var hp_regen_milli: int = 0
	var mana_regen_milli: int = 0
	## Fixed-point speed per tick added to the base speed.
	var speed_bonus: int = 0


func stats(e: Entity) -> HeroStats:
	var st := HeroStats.new()
	# Towers and traps attack too (combat.gd) but are never heroes: no bonuses.
	if not e.is_unit():
		return st
	var ud: GameData.UnitDef = world.data.units[e.type_id]
	st.max_hp = ud.hp
	st.max_mana = ud.mana
	# Evolution traits, aspects and set bonuses (sim/evolution.gd) add on
	# top for heroes and line units alike.
	var eb = world.evolution.bonus_of(e)
	var r := record_of(e)
	if r == null:
		if eb != null:
			_add_evolution(st, eb.stats)
		return st
	var h := def_of(r)
	# The UnitDef already holds level 1 (loader); add only what came since,
	# including the current hybrid form's bonus attributes.
	var form := form_of(r)
	var now: Dictionary = h.derived(r.level, form.get("attr_bonus_milli", {}))
	var first: Dictionary = h.derived(1)
	st.str_pts = now["str"]
	st.agi_pts = now["agi"]
	st.int_pts = now["int"]
	st.primary = h.primary
	st.max_hp += now["hp"] - first["hp"]
	st.max_mana += now["mana"] - first["mana"]
	st.damage_bonus = now["damage"] - first["damage"]
	st.armor_bonus = now["armor"] - first["armor"]
	# Attack speed and regen are not in the UnitDef, so they count in full.
	st.attack_speed_pct = now["attack_speed_pct"]
	st.hp_regen_milli = now["hp_regen_milli"] / Fixed.TICK_RATE
	st.mana_regen_milli = now["mana_regen_milli"] / Fixed.TICK_RATE
	st.speed_bonus = h.speed_per_level * (r.level - 1)
	if eb != null:
		_add_evolution(st, eb.stats)
	return st


static func _add_evolution(st: HeroStats, b: GameData.StatBlock) -> void:
	st.max_hp += b.hp
	st.damage_bonus += b.damage
	st.armor_bonus += b.armor
	st.attack_speed_pct += b.attack_speed_pct
	st.hp_regen_milli += b.hp_regen_milli
	st.speed_bonus += b.speed


# --- Hybrid forms ---

## Research that opens each hybrid form, in form order (hero Ascension at the
## hero building). A gate only counts when some upgrade unlocks it, so data
## without Ascension lines keeps the plain level rule.
const ASCENSION: Array[String] = ["hero_ascension_1", "hero_ascension_2"]
const ASCENSION_NAMES: Array[String] = ["Ascension I", "Ascension II"]
var _gates: Variant = null


func _gate(i: int) -> String:
	if _gates == null:
		var found := {}
		for u: Dictionary in world.data.upgrades.values():
			for lv: Dictionary in u.get("levels", []):
				if ASCENSION.has(str(lv.get("unlocks", ""))):
					found[str(lv["unlocks"])] = true
		_gates = found
	return ASCENSION[i] if i < ASCENSION.size() and (_gates as Dictionary).has(ASCENSION[i]) else ""


func _ascended(r: HeroRecord, i: int) -> bool:
	var need := _gate(i)
	return need.is_empty() or world.research_of(r.player).has(need)


## The highest form the hero's level has reached (and its Ascension allows), or {} (base form).
func form_of(r: HeroRecord) -> Dictionary:
	var out := {}
	var forms: Array = def_of(r).forms
	for i in forms.size():
		var f: Dictionary = forms[i]
		if f["level"] <= r.level and _ascended(r, i):
			out = f
	return out
