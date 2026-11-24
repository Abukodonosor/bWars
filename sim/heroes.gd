## Hero progression: levels and XP, skill points, stat growth, death and
## revive at an altar, and the per-player hero limit. A hero on the field is an
## ordinary unit entity (tag "hero"); its progress lives in a HeroRecord that
## outlives the entity, so a revived hero comes back at the same level with the
## same skills. Deterministic: records are kept in creation order.
extends RefCounted

const Fixed = preload("fixed.gd")
const GameData = preload("game_data.gd")
const Entity = preload("entity.gd")
const AbilityState = preload("ability_state.gd")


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


## Untyped: world.gd preloads this file, so a typed reference would be cyclic.
## Weak so World <-> module is not a reference cycle (RefCounted would leak).
var _world_ref: WeakRef
var world:
	get:
		return _world_ref.get_ref()
var records: Array[HeroRecord] = []
## Set while revive spawns the entity, so attach() reuses the record.
var _reviving: HeroRecord = null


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


## XP needed for the next level, or -1 at max level.
func xp_to_next(r: HeroRecord) -> int:
	var h := def_of(r)
	return -1 if r.level >= h.max_level else h.xp_for_level(r.level + 1)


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
	var ud: GameData.UnitDef = world.data.units[e.type_id]
	st.max_hp = ud.hp
	st.max_mana = ud.mana
	var r := record_of(e)
	if r == null:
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
	return st


# --- Hybrid forms ---

## The highest form the hero's level has reached, or {} (base form).
func form_of(r: HeroRecord) -> Dictionary:
	var out := {}
	for f: Dictionary in def_of(r).forms:
		if f["level"] <= r.level:
			out = f
	return out


## Unit type the hero should be right now (base id or the form's id).
func form_type(r: HeroRecord) -> String:
	return str(form_of(r).get("id", r.type_id))


## Abilities granted by reached forms, in form order (never cost points).
func granted_abilities(e: Entity) -> Array[String]:
	var out: Array[String] = []
	var r := record_of(e)
	if r == null:
		return out
	for f: Dictionary in def_of(r).forms:
		if f["level"] <= r.level:
			for ab: String in f["abilities"]:
				if not out.has(ab):
					out.append(ab)
	return out


## Switches the entity to the form its level calls for: type id (model,
## size, speed, attack), granted abilities. Stats are derived, so they apply
## at once. Returns the form name when it changed, else "".
func _evolve(e: Entity, r: HeroRecord) -> String:
	var target := form_type(r)
	if e.type_id == target:
		return ""
	var from := e.type_id
	e.type_id = target
	e.radius = (world.data.units[target] as GameData.UnitDef).radius
	for ab in granted_abilities(e):
		r.learned[ab] = maxi(1, int(r.learned.get(ab, 0)))
		if e.ability_state != null:
			e.ability_state.levels[ab] = r.learned[ab]
	world.abilities._derive(e)
	var name: String = str(form_of(r).get("name", target))
	world._event("hero_transformed", {"id": e.id, "player": e.owner, "from_type": from, "to_type": target,
		"form": name, "level": r.level})
	return name


func max_hp(e: Entity) -> int:
	return stats(e).max_hp


func max_mana(e: Entity) -> int:
	return stats(e).max_mana


## Flat bonuses from level and attributes, for the combat hooks.
func bonus_damage(e: Entity) -> int:
	return stats(e).damage_bonus


func bonus_armor(e: Entity) -> int:
	return stats(e).armor_bonus


func bonus_speed(e: Entity) -> int:
	return stats(e).speed_bonus


## Hero level needed to learn the next rank of `ability_id` (WC3: ranks at
## levels 1/3/5, the ultimate at 6; both numbers come from data).
func required_level(r: HeroRecord, ability_id: String) -> int:
	var h := def_of(r)
	var rank: int = r.learned.get(ability_id, 0)
	var a: GameData.AbilityDef = world.data.abilities[ability_id]
	if a.ultimate:
		return h.ultimate_level + h.ability_level_step * rank
	return 1 + h.ability_level_step * rank


func learn_error(e: Entity, ability_id: String) -> String:
	var r := record_of(e)
	if r == null:
		return "only heroes learn abilities"
	var h := def_of(r)
	if not h.abilities.has(ability_id):
		return "this hero has no such ability"
	if r.points <= 0:
		return "no skill points"
	var a: GameData.AbilityDef = world.data.abilities[ability_id]
	if int(r.learned.get(ability_id, 0)) >= a.max_level:
		return "already at max rank"
	if r.level < required_level(r, ability_id):
		return "requires hero level %d" % required_level(r, ability_id)
	return ""


## Aura rank follows the hero level (1, then +1 every ability_level_step).
func aura_level(e: Entity) -> int:
	var r := record_of(e)
	if r == null:
		return 1
	var h := def_of(r)
	var a: GameData.AbilityDef = world.data.abilities.get(h.aura)
	var lvl := 1 + (r.level - 1) / h.ability_level_step
	return mini(lvl, a.max_level) if a != null else lvl


# --- Training limit ---

func max_heroes(player: int, hero_type: String) -> int:
	var h: GameData.HeroDef = world.data.heroes[hero_type]
	var f: GameData.FactionDef = world.data.factions.get(h.faction)
	return f.max_heroes if f != null else 1


## Why `player` may not queue `unit_type`, or "" (non-heroes always pass).
## Counts living, dead and queued heroes, as WC3 does.
func train_error(player: int, unit_type: String) -> String:
	if not world.data.heroes.has(unit_type):
		return ""
	var n := heroes_of(player).size()
	for e: Entity in world.entities():
		if e.alive and e.owner == player and e.kind == Entity.Kind.BUILDING:
			for u in e.production:
				if world.data.heroes.has(u):
					n += 1
	if n >= max_heroes(player, unit_type):
		return "hero limit reached"
	return ""


# --- Lifecycle ---

## Called by abilities.on_spawn for every new hero entity.
func attach(e: Entity) -> HeroRecord:
	var r := _reviving
	if r == null:
		r = HeroRecord.new()
		r.player = e.owner
		r.type_id = (world.data.heroes[e.type_id] as GameData.HeroDef).id
		records.append(r)
	r.entity_id = e.id
	r.dead = false
	e.hp = max_hp(e)
	return r


func learn(e: Entity, ability_id: String) -> void:
	var r := record_of(e)
	r.points -= 1
	r.learned[ability_id] = int(r.learned.get(ability_id, 0)) + 1
	e.ability_state.levels[ability_id] = r.learned[ability_id]
	world._event("ability_learned", {"id": e.id, "player": e.owner, "ability": ability_id,
		"level": r.learned[ability_id]})


func add_xp(e: Entity, amount: int) -> void:
	var r := record_of(e)
	if r == null or amount <= 0:
		return
	var h := def_of(r)
	if r.level >= h.max_level:
		return
	r.xp += amount
	world._event("hero_xp", {"id": e.id, "player": e.owner, "amount": amount, "xp": r.xp})
	while r.level < h.max_level and r.xp >= h.xp_for_level(r.level + 1):
		var old_hp := max_hp(e)
		var old_mana := max_mana(e)
		r.level += 1
		r.points += 1
		_evolve(e, r)
		# Growth is added to current values, so a level-up mid-fight helps.
		e.hp += max_hp(e) - old_hp
		if e.ability_state != null:
			e.ability_state.mana_milli += (max_mana(e) - old_mana) * 1000
		world._event("hero_level_up", {"id": e.id, "player": e.owner, "level": r.level, "points": r.points})


## XP for a death: shared evenly by the killer's heroes within their XP radius
## of the victim. Buildings and own units give nothing; creeps give the
## hero's creep percentage.
func on_death(victim: Entity, killer_owner: int) -> void:
	if victim.kind != Entity.Kind.UNIT:
		return
	var r := record_of(victim)
	if r != null:
		r.dead = true
		r.entity_id = -1
		world._event("hero_died", {"player": r.player, "hero": r.type_id, "level": r.level})
	if killer_owner < 0 or killer_owner == victim.owner:
		return
	var takers: Array[Entity] = []
	for e: Entity in world.entities():
		if e.alive and e.owner == killer_owner and is_hero(e) and not e.hidden:
			var h: GameData.HeroDef = world.data.heroes[e.type_id]
			if Fixed.dist(e.position, victim.position) <= h.xp_radius:
				takers.append(e)
	if takers.is_empty():
		return
	var vd: GameData.UnitDef = world.data.units[victim.type_id]
	var victim_level: int = r.level if r != null else vd.level
	for e in takers:
		var h: GameData.HeroDef = world.data.heroes[e.type_id]
		var amount := 0
		if r != null:
			amount = h.xp_hero_per_level * r.level
		else:
			amount = vd.xp_bounty if vd.xp_bounty >= 0 else h.xp_unit_base + h.xp_unit_per_tier * (vd.tier - 1)
		if victim.owner < 0:
			amount = amount * h.xp_creep_pct / 100
		amount = amount * xp_scale_pct(h, level_of(e), victim_level) / 100
		add_xp(e, amount / takers.size())


## Percent of kill XP a hero of `hero_level` gets for a victim of
## `victim_level`: full at or below the victim's level, then minus
## xp_falloff_pct per level above it, never under xp_min_pct.
static func xp_scale_pct(h: GameData.HeroDef, hero_level: int, victim_level: int) -> int:
	var above := maxi(0, hero_level - victim_level)
	return clampi(100 - h.xp_falloff_pct * above, mini(h.xp_min_pct, 100), 100)


# --- Revive ---

func revive_cost(r: HeroRecord) -> Dictionary:
	var h := def_of(r)
	var pct := h.revive_cost_pct + h.revive_cost_per_level_pct * (r.level - 1)
	var out := {}
	var cost: Dictionary = world.data.units[r.type_id].cost
	for k: String in cost:
		out[k] = cost[k] * pct / 100
	return out


func revive_ticks(r: HeroRecord) -> int:
	var h := def_of(r)
	return h.revive_ticks + h.revive_per_level_ticks * (r.level - 1)


func _dead_record(player: int, hero_type: String) -> HeroRecord:
	for r in records:
		if r.player == player and r.type_id == hero_type and r.dead and r.altar_id < 0:
			return r
	return null


func apply_revive(cmd) -> void:
	var altar: Entity = world.get_entity(cmd.target_id)
	var r := _dead_record(cmd.player, cmd.type_id)
	if altar == null or altar.kind != Entity.Kind.BUILDING or altar.owner != cmd.player or altar.constructing \
			or not (world.data.buildings[altar.type_id] as GameData.BuildingDef).has_tag(GameData.TAG_ALTAR):
		world._reject(cmd, "revive at your finished altar")
	elif r == null:
		world._reject(cmd, "no dead hero to revive")
	elif not world.data.buildings[altar.type_id].produces.has(r.type_id):
		world._reject(cmd, "this altar cannot revive that hero")
	elif not world._can_afford(cmd.player, revive_cost(r)):
		world._reject(cmd, "not enough resources")
	else:
		r.revive_paid = revive_cost(r)
		world._pay(cmd.player, r.revive_paid)
		r.altar_id = altar.id
		r.revive_left = revive_ticks(r)
		world._event("hero_revive_started", {"player": r.player, "hero": r.type_id, "altar": altar.id,
			"ticks": r.revive_left})


func tick() -> void:
	for r in records:
		if not r.dead or r.altar_id < 0:
			continue
		var altar: Entity = world.get_entity(r.altar_id)
		if altar == null:
			world.add_resources(r.player, r.revive_paid)
			r.altar_id = -1
			world._event("hero_revive_cancelled", {"player": r.player, "hero": r.type_id})
			continue
		r.revive_left -= 1
		if r.revive_left > 0:
			continue
		_reviving = r
		var e: Entity = world.spawn_unit(form_type(r), r.player, world._exit_point(altar))
		_reviving = null
		r.altar_id = -1
		r.revive_paid = {}
		world._event("hero_revived", {"id": e.id, "player": r.player, "hero": r.type_id, "level": r.level})


func hash_into(h) -> void:
	h.add_int(records.size())
	for r in records:
		r.hash_into(h)
