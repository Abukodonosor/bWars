## Applies tuning multipliers (sim/tuning.gd) to a COPY of a GameData.
##
## The copy shares every untouched table with the source; the tables a
## multiplier changes (units, buildings, mutations, traits, super forms,
## abilities, heroes) get fresh dictionaries of cloned definitions. The source
## GameData and the data files are never modified.
##
## What each multiplier scales (all integer math):
##   move/worker/flyer_speed  unit speed + acceleration by movement class (workers:
##                            gatherers or tag "worker"; flyers: air), hero per-level speed
##   projectile_speed         attack projectile speed, barrage effect speed
##   unit_hp / building_hp    max hp (heroes: also hp per level)
##   unit_damage              non-hero unit and building attack damage
##   hero_damage              hero (and form) attack damage, damage per level
##   ability_damage           damage / barrage amount, dot / plague / attach dps
##   healing                  heal amount, hot / heal_zone hps
##   attack_speed             attack cooldown and windup divided (2.0 = twice as fast)
##   build/mutation/training_time  building, mutation (+ trait, super form), unit build ticks
##   gather_rate              gather time divided (amount per trip unchanged)
##   income                   building passive income
##   supply_cap               supply each building provides (World.max_supply too, in World)
##   hero_xp                  XP table thresholds divided (2.0 = levels twice as fast)
##   vision_range             unit sight (day / night) and acquire range, building sight
##   resource_amounts         read at spawn by World.spawn_resource (not a definition)
extends RefCounted

const GameData = preload("game_data.gd")
const Tuning = preload("tuning.gd")
const DataLoader = preload("data_loader.gd")

const DAMAGE_EFFECTS: Array[String] = ["damage", "barrage"]
const DPS_EFFECTS: Array[String] = ["dot", "plague", "attach"]
const HEAL_RATE_EFFECTS: Array[String] = ["hot", "heal_zone"]


## World.set_rules: resolve the match's tuning, swap in a tuned copy of the
## data and scale the supply ceiling. Classic (all 1.0) keeps the data as is.
static func install(world, rules) -> void:
	world.tuning = Tuning.to_milli(rules.tuning_values(Tuning.load_file(DataLoader.default_data_dir())))
	if Tuning.is_identity(world.tuning):
		return
	world.data = apply(world.data, world.tuning)
	world.max_supply = Tuning.mul(world.max_supply, world.tuning["supply_cap"])


## Resource node amount after tuning (World.spawn_resource).
static func resource_amount(world, amount: int) -> int:
	return Tuning.mul(amount, int(world.tuning.get("resource_amounts", Tuning.MILLI)))


static func apply(src: GameData, m: Dictionary) -> GameData:
	var out := _clone(src) as GameData
	out.units = _clone_all(src.units)
	out.buildings = _clone_all(src.buildings)
	out.mutations = _clone_all(src.mutations)
	out.evo_steps = _clone_all(src.evo_steps)
	out.traits = _clone_all(src.traits)
	out.super_forms = _clone_all(src.super_forms)
	out.abilities = _clone_all(src.abilities)
	out.heroes = _clone_all(src.heroes)
	for u: GameData.UnitDef in out.units.values():
		_unit(u, m, u.tags.has(GameData.TAG_HERO))
	for b: GameData.BuildingDef in out.buildings.values():
		_building(b, m)
	for d in out.mutations.values():
		d.ticks = Tuning.mul(d.ticks, m["mutation_time"])
	for d in out.evo_steps.values():
		d.ticks = Tuning.mul(d.ticks, m["mutation_time"])
	for d in out.traits.values():
		d.ticks = Tuning.mul(d.ticks, m["mutation_time"])
	for d in out.super_forms.values():
		d.ticks = Tuning.mul(d.ticks, m["mutation_time"])
	for a: GameData.AbilityDef in out.abilities.values():
		var effects: Array[GameData.EffectDef] = []
		for f: GameData.EffectDef in a.effects:
			var c := _clone(f) as GameData.EffectDef
			_effect(c, m)
			effects.append(c)
		a.effects = effects
	for h: GameData.HeroDef in out.heroes.values():
		_hero(h, out.units.get(h.id), m)
	return out


static func _unit(u: GameData.UnitDef, m: Dictionary, hero: bool) -> void:
	var sp: int = m["move_speed"]
	if u.gather_amount > 0 or u.tags.has("worker"):
		sp = m["worker_speed"]
	elif u.air:
		sp = m["flyer_speed"]
	u.speed = Tuning.mul(u.speed, sp)
	u.acceleration = maxi(1, Tuning.mul(u.acceleration, sp))
	u.hp = maxi(1, Tuning.mul(u.hp, m["unit_hp"]))
	_attack(u, m, m["hero_damage"] if hero else m["unit_damage"])
	u.build_ticks = Tuning.mul(u.build_ticks, m["training_time"])
	u.gather_ticks = Tuning.div(u.gather_ticks, m["gather_rate"])
	_vision(u, m)


## Attack fields shared by units and building weapons.
static func _attack(u: GameData.UnitDef, m: Dictionary, dmg: int) -> void:
	u.attack_damage = Tuning.mul(u.attack_damage, dmg)
	u.projectile_speed = Tuning.mul(u.projectile_speed, m["projectile_speed"])
	u.attack_cooldown_ticks = Tuning.div(u.attack_cooldown_ticks, m["attack_speed"])
	u.attack_windup_ticks = mini(u.attack_cooldown_ticks, Tuning.div(u.attack_windup_ticks, m["attack_speed"]))


static func _vision(u: GameData.UnitDef, m: Dictionary) -> void:
	var v: int = m["vision_range"]
	u.acquire_range = Tuning.mul(u.acquire_range, v)
	if u.vision_day >= 0:
		u.vision_day = Tuning.mul(u.vision_day, v)
	if u.vision_night >= 0:
		u.vision_night = Tuning.mul(u.vision_night, v)


static func _building(b: GameData.BuildingDef, m: Dictionary) -> void:
	b.hp = maxi(1, Tuning.mul(b.hp, m["building_hp"]))
	b.build_ticks = Tuning.mul(b.build_ticks, m["build_time"])
	b.supply = Tuning.mul(b.supply, m["supply_cap"])
	b.sight = Tuning.mul(b.sight, m["vision_range"])
	var inc := {}
	for r: String in b.income:
		inc[r] = Tuning.mul(int(b.income[r]), m["income"])
	b.income = inc
	if b.weapon != null:
		b.weapon = _clone(b.weapon) as GameData.UnitDef
		_attack(b.weapon, m, m["unit_damage"])
		_vision(b.weapon, m)


static func _effect(f: GameData.EffectDef, m: Dictionary) -> void:
	if f.type == "barrage":
		f.speed = maxi(1, Tuning.mul(f.speed, m["projectile_speed"]))
	var k := ""
	if DAMAGE_EFFECTS.has(f.type) or DPS_EFFECTS.has(f.type):
		k = "ability_damage"
	elif f.type == "heal" or HEAL_RATE_EFFECTS.has(f.type):
		k = "healing"
	if k.is_empty():
		return
	f.amount = Tuning.mul(f.amount, m[k])
	f.amount_per_level = Tuning.mul(f.amount_per_level, m[k])
	f.dps_milli_per_tick = Tuning.mul(f.dps_milli_per_tick, m[k])
	f.dps_per_level_milli_per_tick = Tuning.mul(f.dps_per_level_milli_per_tick, m[k])


static func _hero(h: GameData.HeroDef, u: GameData.UnitDef, m: Dictionary) -> void:
	var sp: int = m["flyer_speed"] if u != null and u.air else m["move_speed"]
	h.speed_per_level = Tuning.mul(h.speed_per_level, sp)
	h.hp_per_level = Tuning.mul(h.hp_per_level, m["unit_hp"])
	h.dmg_per_level_milli = Tuning.mul(h.dmg_per_level_milli, m["hero_damage"])
	var table: Array[int] = []
	for xp: int in h.xp_table:
		table.append(Tuning.div(xp, m["hero_xp"]))
	h.xp_table = table


static func _clone_all(defs: Dictionary) -> Dictionary:
	var out := {}
	for k in defs:
		out[k] = _clone(defs[k])
	return out


## Shallow copy of every script variable; containers are duplicated (one
## level) so per-definition edits never reach the source.
static func _clone(o: Object) -> Object:
	var c: Object = o.get_script().new()
	for p: Dictionary in o.get_property_list():
		if not (int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		var v: Variant = o.get(p["name"])
		if v is Array or v is Dictionary:
			v = v.duplicate()
		c.set(p["name"], v)
	return c
