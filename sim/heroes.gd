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


## "Needs Ascension I" while the hero's level has reached a form its
## Ascension research has not opened yet, else "".
func waiting_form(r: HeroRecord) -> String:
	var forms: Array = def_of(r).forms
	for i in forms.size():
		if forms[i]["level"] <= r.level and not _ascended(r, i):
			return "Needs " + ASCENSION_NAMES[mini(i, ASCENSION_NAMES.size() - 1)]
	return ""


## A research finished (research.gd): heroes waiting on Ascension evolve now.
func on_research(player: int) -> void:
	for r in records:
		if r.player != player or r.dead:
			continue
		var e: Entity = world.get_entity(r.entity_id)
		if e != null and e.alive:
			_evolve(e, r)


## Unit type the hero should be right now (base id or the form's id).
func form_type(r: HeroRecord) -> String:
	return str(form_of(r).get("id", r.type_id))


## Abilities granted by reached forms, in form order (never cost points).
func granted_abilities(e: Entity) -> Array[String]:
	var out: Array[String] = []
	var r := record_of(e)
	if r == null:
		return out
	for ab in _grant_order(r, false):
		if not out.has(ab):
			out.append(ab)
	return out


## Abilities that come from forms and unlocks, by level. With `all`, also
## the locked ones and every choice option (the bar shows them greyed so
## hotkeys never shift); otherwise only what this hero has now.
func _grant_order(r: HeroRecord, all: bool) -> Array[String]:
	var h := def_of(r)
	var rows: Array = []
	for fi in h.forms.size():
		var f: Dictionary = h.forms[fi]
		# A form's spells wait for its Ascension like the form itself.
		var at: int = f["level"] if all or _ascended(r, fi) else 1 << 30
		for ab: String in f["abilities"]:
			rows.append([at, ab])
	for i in h.unlocks.size():
		var u: Dictionary = h.unlocks[i]
		if u["kind"] == "ability":
			rows.append([u["level"], u["ability"]])
		elif u["kind"] == "choice":
			for ab: String in u["options"]:
				if all or r.choices.get(i, "") == ab:
					rows.append([u["level"], ab])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var out: Array[String] = []
	for row: Array in rows:
		if (all or row[0] <= r.level) and not out.has(row[1]):
			out.append(row[1])
	return out


## Full bar order for a hero: its 4 abilities, then everything forms and
## unlocks can give (locked included). The client greys what is not owned.
func bar_order(e: Entity) -> Array[String]:
	var r := record_of(e)
	var out: Array[String] = []
	if r == null:
		return out
	out.assign(def_of(r).abilities)
	for ab in _grant_order(r, true):
		if not out.has(ab):
			out.append(ab)
	return out


## Level that unlocks `ability_id` for this hero (0 = not an unlock), and
## whether it is a choice option still to be picked.
func unlock_level(e: Entity, ability_id: String) -> int:
	var r := record_of(e)
	if r == null:
		return 0
	for f: Dictionary in def_of(r).forms:
		if (f["abilities"] as Array).has(ability_id):
			return f["level"]
	for u: Dictionary in def_of(r).unlocks:
		if u["ability"] == ability_id or (u["options"] as Array).has(ability_id):
			return u["level"]
	return 0


## Index of the choice unlock offering `ability_id`, or -1.
func _choice_index(r: HeroRecord, ability_id: String) -> int:
	var h := def_of(r)
	for i in h.unlocks.size():
		if h.unlocks[i]["kind"] == "choice" and (h.unlocks[i]["options"] as Array).has(ability_id):
			return i
	return -1


## Every unlock with whether it is reached, for the client's path view:
## [{"level", "kind", "name", "unlocked", ...unlock fields}], forms included.
func unlock_path(e: Entity) -> Array[Dictionary]:
	var r := record_of(e)
	var out: Array[Dictionary] = []
	if r == null:
		return out
	var h := def_of(r)
	for f: Dictionary in h.forms:
		out.append({"level": f["level"], "kind": "form", "name": f["name"], "form": f["id"], "unlocked": f["level"] <= r.level})
	for i in h.unlocks.size():
		var u: Dictionary = h.unlocks[i].duplicate()
		u["unlocked"] = u["level"] <= r.level
		u["name"] = unlock_name(u)
		u["chosen"] = r.choices.get(i, "")
		out.append(u)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["level"] < b["level"])
	return out


## Display name of an unlock: data "name", else from what it gives.
func unlock_name(u: Dictionary) -> String:
	if not str(u.get("name", "")).is_empty():
		return u["name"]
	match u["kind"]:
		"ability":
			return world.data.abilities[u["ability"]].name
		"choice":
			return "Choose: " + " or ".join((u["options"] as Array).map(func(a: String) -> String: return world.data.abilities[a].name))
		"aura_radius":
			return "Wider aura (+%.1f)" % Fixed.to_float(u["radius_bonus"])
		"mutation_speed":
			return "Mutations %d%% faster nearby" % u["percent"]
		"item_slot":
			return "Item slot"
		"revive":
			return "Cheaper, faster revive"
	return u["kind"]


func _reached(r: HeroRecord, kind: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for u: Dictionary in def_of(r).unlocks:
		if u["kind"] == kind and u["level"] <= r.level:
			out.append(u)
	return out


## Extra radius on the hero's own aura (fixed-point).
func aura_radius_bonus(e: Entity) -> int:
	var r := record_of(e)
	var total := 0
	if r != null:
		for u in _reached(r, "aura_radius"):
			total += u["radius_bonus"]
		# Hero Aura research: flat radius in world units (milli = fixed point).
		total += world.research_sys.player_mods(r.player, "aura_radius").y
	return total


func item_slots(r: HeroRecord) -> int:
	return _reached(r, "item_slot").size()


## Abilities from forms and unlocks are owned at rank 1 (choices once picked).
func _sync_grants(e: Entity, r: HeroRecord) -> void:
	for ab in granted_abilities(e):
		if int(r.learned.get(ab, 0)) <= 0:
			r.learned[ab] = 1
		if e.ability_state != null:
			e.ability_state.levels[ab] = r.learned[ab]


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
	world.abilities._derive(e)
	_sync_grants(e, r)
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
	var ci := _choice_index(r, ability_id)
	if ci >= 0:
		if r.level < h.unlocks[ci]["level"]:
			return "unlocks at level %d" % h.unlocks[ci]["level"]
		if r.choices.has(ci):
			return "already chosen"
		return ""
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


# --- Training limit, tier gating, one of each ---

## The player's faction: that of their oldest non-neutral building, else of
## their oldest unit ("" if none). Mercenaries ask this, not their own faction.
func player_faction(player: int) -> String:
	var unit_faction := ""
	for e: Entity in world.entities():
		if not e.alive or e.owner != player:
			continue
		if e.kind == Entity.Kind.BUILDING:
			var bf: String = (world.data.buildings[e.type_id] as GameData.BuildingDef).faction
			if bf != "neutral" and world.data.factions.has(bf):
				return bf
		elif e.kind == Entity.Kind.UNIT and unit_faction.is_empty():
			var uf: String = (world.data.units[e.type_id] as GameData.UnitDef).faction
			if world.data.factions.has(uf):
				unit_faction = uf
	return unit_faction


func _faction_def(player: int, hero_type: String) -> GameData.FactionDef:
	var f: GameData.FactionDef = world.data.factions.get(player_faction(player))
	if f == null:
		var h: GameData.HeroDef = world.data.heroes.get(hero_type)
		if h != null:
			f = world.data.factions.get(h.faction)
	return f


## Hero limit for `player`: the faction's max_heroes (1 without a faction),
## capped by the match's hero_limit, or none when heroes are off.
func max_heroes(player: int, hero_type: String) -> int:
	if not world.rules.heroes_allowed:
		return 0
	var f := _faction_def(player, hero_type)
	return mini(f.max_heroes if f != null else 1, world.rules.hero_limit)


## Highest tier among the player's finished buildings (0 = none).
func player_tier(player: int) -> int:
	var best := 0
	for e: Entity in world.entities():
		if e.alive and e.owner == player and e.kind == Entity.Kind.BUILDING and not e.constructing:
			best = maxi(best, (world.data.buildings[e.type_id] as GameData.BuildingDef).tier)
	return best


## Tier needed to start the player's next hero (slot = heroes already owned).
func tier_for_slot(player: int, hero_type: String, slot: int) -> int:
	var f := _faction_def(player, hero_type)
	var tiers: Array[int] = f.hero_tiers if f != null else ([1, 2, 3] as Array[int])
	if tiers.is_empty():
		return 1
	return tiers[mini(slot, tiers.size() - 1)]


## Hero ids the player owns (alive, dead, reviving) or has queued anywhere.
func owned_types(player: int) -> Array[String]:
	var out: Array[String] = []
	for r in heroes_of(player):
		out.append(r.type_id)
	for e: Entity in world.entities():
		if e.alive and e.owner == player and e.kind == Entity.Kind.BUILDING:
			for u in e.production:
				if world.data.heroes.has(u):
					out.append(u)
	return out


## Why `player` may not start `unit_type`, or "" (non-heroes always pass).
## Counts living, dead and queued heroes, as WC3 does; one of each hero;
## the k-th hero needs a finished building of the faction's hero_tiers[k-1].
## train_error at a given building: a main base summons only the first hero;
## the second (base tier 2) comes from the hero building.
func summon_error(player: int, building: Entity, unit_type: String) -> String:
	var why := train_error(player, unit_type)
	if not why.is_empty() or building == null or not world.data.heroes.has(unit_type):
		return why
	if (world.data.buildings[building.type_id] as GameData.BuildingDef).base_tier > 0 and not owned_types(player).is_empty():
		return "summon your second hero at the hero building"
	return ""


func train_error(player: int, unit_type: String) -> String:
	if not world.data.heroes.has(unit_type):
		return ""
	var owned := owned_types(player)
	if owned.size() >= max_heroes(player, unit_type):
		return "hero limit reached"
	if owned.has(unit_type):
		return "you already have this hero"
	var need := tier_for_slot(player, unit_type, owned.size())
	# Tier 1 is any start: a player always may own a first hero; the next
	# needs the main base at that tier (base upgrade in place).
	if need > 1 and world.base_tier(player) < need:
		return "requires base tier %d" % need
	return ""


# --- Provider functions for the hero avatar column (Agent I) ---

## The player's heroes in summon order, one dictionary each: {"hero" type id,
## "name", "entity_id" (-1 while dead), "level", "xp", "xp_next" (-1 at max),
## "points", "dead", "reviving", "revive_left" (ticks), "revive_cost",
## "form" (unit type id of the current form), "hotkey" ("F1".. or ""),
## "mercenary", "allied"}. Read-only snapshot; rebuild it after each step.
func hero_list(player: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var rs := heroes_of(player)
	for i in rs.size():
		var r := rs[i]
		var h := def_of(r)
		out.append({"hero": r.type_id, "name": (world.data.units[r.type_id] as GameData.UnitDef).name,
			"entity_id": r.entity_id, "level": r.level, "xp": r.xp, "xp_next": xp_to_next(r),
			"points": r.points, "dead": r.dead, "reviving": r.altar_id >= 0, "revive_left": r.revive_left,
			"revive_cost": revive_cost(r), "form": form_type(r),
			"hotkey": HERO_HOTKEYS[i] if i < HERO_HOTKEYS.size() else "",
			"mercenary": h.mercenary, "allied": h.allied})
	return out


## What an altar or tavern offers `player` (default: the building's owner):
## one dictionary per hero in data order: {"hero", "name", "cost",
## "build_time" (ticks; 0 = instant hire), "available", "reason" (why not, or
## ""), "tier" (tier the next hero slot needs), "mercenary"}.
func hero_choices(building: Entity, player: int = -2) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if building == null or building.kind != Entity.Kind.BUILDING:
		return out
	var who := building.owner if player == -2 else player
	var bd: GameData.BuildingDef = world.data.buildings[building.type_id]
	var slot := owned_types(who).size()
	for hid in bd.produces:
		if not world.data.heroes.has(hid):
			continue
		var ud: GameData.UnitDef = world.data.units[hid]
		var reason := hire_error(who, building, hid) if bd.is_tavern() else summon_error(who, building, hid)
		if reason.is_empty() and not world._can_afford(who, ud.cost):
			reason = "not enough resources"
		out.append({"hero": hid, "name": ud.name, "cost": ud.cost,
			"build_time": 0 if bd.is_tavern() else ud.build_ticks, "available": reason.is_empty(),
			"reason": reason, "tier": tier_for_slot(who, hid, slot),
			"mercenary": (world.data.heroes[hid] as GameData.HeroDef).mercenary})
	return out


# --- Mercenary tavern ---

## Why `player` may not hire `hero_type` at `tavern`, or "" (cost aside).
func hire_error(player: int, tavern: Entity, hero_type: String) -> String:
	if tavern == null or tavern.kind != Entity.Kind.BUILDING:
		return "not a tavern"
	var bd: GameData.BuildingDef = world.data.buildings[tavern.type_id]
	if not bd.is_tavern():
		return "not a tavern"
	if not bd.produces.has(hero_type) or not world.data.heroes.has(hero_type):
		return "this tavern does not offer that hero"
	if int(hires.get(player, 0)) >= bd.tavern_hires:
		return "mercenary already hired"
	var near := false
	for e: Entity in world.entities():
		if e.alive and e.owner == player and e.kind == Entity.Kind.UNIT and not e.hidden \
				and Fixed.dist(e.position, tavern.position) <= bd.tavern_radius + tavern.radius:
			near = true
			break
	if not near:
		return "a unit of yours must stand near the tavern"
	return train_error(player, hero_type)


## Hires a mercenary: pays and spawns it at the tavern at once.
func apply_hire(cmd) -> void:
	var tavern: Entity = world.get_entity(cmd.target_id)
	var reason := hire_error(cmd.player, tavern, cmd.type_id)
	if reason.is_empty() and not world._can_afford(cmd.player, world.data.units[cmd.type_id].cost):
		reason = "not enough resources"
	if not reason.is_empty():
		world._reject(cmd, reason)
		return
	var ud: GameData.UnitDef = world.data.units[cmd.type_id]
	world._pay(cmd.player, ud.cost)
	hires[cmd.player] = int(hires.get(cmd.player, 0)) + 1
	var e: Entity = world.spawn_unit(cmd.type_id, cmd.player, world._exit_point(tavern, ud.radius, ud.air))
	world._event("hero_hired", {"id": e.id, "player": cmd.player, "hero": cmd.type_id, "tavern": tavern.id})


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
	# Level 1 unlocks (element affinity) are owned from the start.
	_sync_grants(e, r)
	e.hp = max_hp(e)
	return r


func learn(e: Entity, ability_id: String) -> void:
	var r := record_of(e)
	var ci := _choice_index(r, ability_id)
	if ci >= 0:
		# A choice is free and final: the other option stays locked out.
		r.choices[ci] = ability_id
	else:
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
	if r.level >= level_cap(h):
		return
	r.xp += amount
	world._event("hero_xp", {"id": e.id, "player": e.owner, "amount": amount, "xp": r.xp})
	while r.level < level_cap(h) and r.xp >= h.xp_for_level(r.level + 1):
		var old_hp := max_hp(e)
		var old_mana := max_mana(e)
		r.level += 1
		r.points += 1
		var form_name := _evolve(e, r)
		_sync_grants(e, r)
		# Growth is added to current values, so a level-up mid-fight helps.
		e.hp += max_hp(e) - old_hp
		if e.ability_state != null:
			e.ability_state.mana_milli += (max_mana(e) - old_mana) * 1000
		var unlocked: Array[Dictionary] = []
		if not form_name.is_empty():
			unlocked.append({"kind": "form", "name": form_name})
		for u: Dictionary in h.unlocks:
			if u["level"] == r.level:
				unlocked.append({"kind": u["kind"], "name": unlock_name(u)})
		world._event("hero_level_up", {"id": e.id, "player": e.owner, "level": r.level, "points": r.points,
			"unlocks": unlocked})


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
	if killer_owner < 0 or world.allied(killer_owner, victim.owner):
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
	var cut := 0
	for u in _reached(r, "revive"):
		cut += u["cost_percent"]
	pct = pct * clampi(100 + cut, 10, 100) / 100
	# Hero Recall research (stat "revive") makes every revive cheaper and faster.
	pct = pct * clampi(100 + world.research_sys.player_mods(r.player, "revive").x, 10, 100) / 100
	var out := {}
	var cost: Dictionary = world.data.units[r.type_id].cost
	for k: String in cost:
		out[k] = cost[k] * pct / 100
	return out


func revive_ticks(r: HeroRecord) -> int:
	var h := def_of(r)
	var cut := 0
	for u in _reached(r, "revive"):
		cut += u["time_percent"]
	var t: int = (h.revive_ticks + h.revive_per_level_ticks * (r.level - 1)) * clampi(100 + cut, 10, 100) / 100
	return maxi(1, t * clampi(100 + world.research_sys.player_mods(r.player, "revive").x, 10, 100) / 100)


func _dead_record(player: int, hero_type: String) -> HeroRecord:
	for r in records:
		if r.player == player and r.type_id == hero_type and r.dead and r.altar_id < 0:
			return r
	return null


func apply_revive(cmd) -> void:
	var altar: Entity = world.get_entity(cmd.target_id)
	var r := _dead_record(cmd.player, cmd.type_id)
	if altar == null or altar.kind != Entity.Kind.BUILDING or altar.owner != cmd.player or altar.constructing \
			or not ((world.data.buildings[altar.type_id] as GameData.BuildingDef).has_tag(GameData.TAG_ALTAR)
				or (world.data.buildings[altar.type_id] as GameData.BuildingDef).base_tier > 0):
		world._reject(cmd, "revive at your finished altar")
	elif r == null:
		world._reject(cmd, "no dead hero to revive")
	elif not world.data.buildings[altar.type_id].produces.has(r.type_id) and not def_of(r).mercenary:
		# Mercenaries revive at any own altar (WC3); faction heroes at theirs.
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
	_speed_up_mutations()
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


## Mutation-speed unlocks: a worker mutating inside an own building within
## the hero's radius banks the percent each tick and loses an extra tick of
## mutation time per 100 banked. The strongest nearby hero counts (no
## stacking); integer math, id order.
func _speed_up_mutations() -> void:
	var auras: Array = []
	for r in records:
		if r.dead:
			continue
		var e: Entity = world.get_entity(r.entity_id)
		if e == null:
			continue
		for u in _reached(r, "mutation_speed"):
			auras.append([r.player, e.position, u["radius"], u["percent"]])
	if auras.is_empty() and _mutation_acc.is_empty():
		return
	var kept := {}
	for e: Entity in world.entities():
		if not e.alive or not e.mutating:
			continue
		var best := 0
		for a: Array in auras:
			if a[0] == e.owner and Fixed.dist(a[1], e.position) <= a[2]:
				best = maxi(best, a[3])
		if best <= 0:
			continue
		var acc: int = int(_mutation_acc.get(e.id, 0)) + best
		var extra := acc / 100
		if extra > 0 and e.timer > 1:
			e.timer = maxi(1, e.timer - extra)
		kept[e.id] = acc - extra * 100
	_mutation_acc = kept


func hash_into(h) -> void:
	h.add_int(records.size())
	for r in records:
		r.hash_into(h)
	var hk := hires.keys()
	hk.sort()
	for k: int in hk:
		h.add_int(k)
		h.add_int(hires[k])
	var keys := _mutation_acc.keys()
	keys.sort()
	for k: int in keys:
		h.add_int(k)
		h.add_int(_mutation_acc[k])
