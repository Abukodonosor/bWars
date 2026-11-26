## Hero play: spends skill points in the plan's order (data/ai/plans
## hero_skills, then ultimate first and the hero's own order), picks choice
## unlocks, casts with priorities and mana management, and pulls the hero out
## to heal before it dies (training and reviving are in Production).
##
## Cast priority in a fight: disable the most dangerous target (the enemy hero
## ranks high), area spells on clumps, summons, self spells when surrounded
## (the ultimate waits for a big fight), then single-target damage. While an
## enemy hero is in sight, mana for the disable is kept in reserve.
extends RefCounted

const Fixed = preload("../fixed.gd")
const GameData = preload("../game_data.gd")
const Entity = preload("../entity.gd")

const RETREAT_HP_PCT := 35
const REJOIN_HP_PCT := 75
const CAST_RANGE_PAD := 6 * Fixed.SCALE
## Class order: what the hero casts first.
const PRIORITY: Array[String] = ["disable_unit", "aoe_point", "summon_point", "self_aoe", "self_buff", "nuke_unit", "heal_unit"]

var _bot_ref: WeakRef
var bot:
	get:
		return _bot_ref.get_ref()


func _init(b) -> void:
	_bot_ref = weakref(b)


## Skill points and choices (runs with production).
func manage() -> void:
	var w = bot.world
	for h: Entity in bot.snap.heroes:
		if bot.budget() <= 0:
			return
		var r = w.heroes.record_of(h)
		if r == null:
			continue
		for c: String in bot.plan.get("hero_choices", []):
			if w.heroes.learn_error(h, c).is_empty() and bot.learn(h, c):
				return
		if r.points <= 0:
			continue
		var pick := next_skill(w, h, r, bot.plan.get("hero_skills", []))
		if not pick.is_empty():
			bot.learn(h, pick)


## The next ability to learn: the first learnable entry of `order` not yet
## used up, else the ultimate, else the hero's abilities in order.
static func next_skill(w, h: Entity, r, order: Array) -> String:
	var used := {}
	for ab: String in order:
		used[ab] = int(used.get(ab, 0)) + 1
		if int(r.learned.get(ab, 0)) < used[ab] and w.heroes.learn_error(h, ab).is_empty():
			return ab
	var hd: GameData.HeroDef = w.data.heroes[h.type_id]
	for ab: String in hd.abilities:
		var a: GameData.AbilityDef = w.data.abilities.get(ab)
		if a != null and a.ultimate and w.heroes.learn_error(h, ab).is_empty():
			return ab
	for ab: String in hd.abilities:
		if w.heroes.learn_error(h, ab).is_empty():
			return ab
	return ""


## Casting and retreating (runs with micro).
func micro() -> void:
	if not bool(bot.difficulty["hero_micro"]):
		return
	var w = bot.world
	var army = bot.army
	for h: Entity in bot.snap.heroes:
		if bot.budget() <= 0:
			return
		var hp_max: int = w.max_hp(h)
		var near: Array = []
		bot.snap.hostiles_near(h.position, (bot.unit_def(h) as GameData.UnitDef).acquire_range + CAST_RANGE_PAD, near, false, true)
		if army.is_retreating(h):
			if h.hp * 100 >= hp_max * REJOIN_HP_PCT or near.is_empty() and h.hp * 100 >= hp_max * 50:
				army.end_retreat(h)
			elif h.order == Entity.Order.IDLE and not near.is_empty():
				bot.move([h], _safe_point())
			continue
		if near.is_empty() or h.order == Entity.Order.CAST or h.windup_timer > 0:
			continue
		if h.hp * 100 < hp_max * RETREAT_HP_PCT:
			if bot.move([h], _safe_point()):
				army.start_retreat(h)
			continue
		_cast(h, near)


## Healers if any are near the rally point, else the rally point, else home.
func _safe_point() -> Vector2i:
	for u: Entity in bot.snap.fighters:
		if bot.snap.role.get(u.id, "") == "healer" and Fixed.dist(u.position, bot.terrain.rally) <= 15 * Fixed.SCALE:
			return u.position
	return bot.terrain.rally


func _cast(h: Entity, near: Array) -> void:
	var w = bot.world
	var enemy_hero := false
	for e: Entity in near:
		if w.heroes.is_hero(e):
			enemy_hero = true
			break
	# Mana kept for the disable while an enemy hero is around.
	var reserve := 0
	var by_class := {}
	for ab: String in w.abilities.abilities_of(h):
		var a: GameData.AbilityDef = w.data.abilities.get(ab)
		var cls: String = bot.micro._class_of(a)
		if cls.is_empty() or w.abilities.level_of(h, ab) <= 0:
			continue
		if not by_class.has(cls):
			by_class[cls] = []
		by_class[cls].append(a)
		if cls == "disable_unit" and enemy_hero:
			reserve = maxi(reserve, a.mana_at(w.abilities.level_of(h, ab)))
	var mana: int = w.abilities.mana(h)
	for cls: String in PRIORITY:
		for a: GameData.AbilityDef in by_class.get(cls, []):
			if a.autocast and w.abilities.autocast_on(h, a.id):
				continue
			if not w.abilities.ready_error(h, a.id).is_empty():
				continue
			var cost := a.mana_at(w.abilities.level_of(h, a.id))
			if cls != "disable_unit" and mana - cost < reserve:
				continue
			# Big spells wait for big fights.
			var min_n := 6 if a.ultimate else (2 if cls == "aoe_point" else 3)
			if cls == "heal_unit":
				if _heal(h, a):
					return
				continue
			if bot.micro.use_ability(h, a, near, min_n):
				bot.last_action = "Hero casts %s" % a.name
				return


func _heal(h: Entity, a: GameData.AbilityDef) -> bool:
	var w = bot.world
	var allies: Array = []
	for u: Entity in bot.army.fight_units():
		allies.append({"id": u.id, "hp": u.hp, "max_hp": w.max_hp(u), "hero": w.heroes.is_hero(u),
			"in_range": Fixed.dist(u.position, h.position) <= a.range + 2 * Fixed.SCALE})
	var pick: int = bot.micro.healer_pick(allies)
	if pick < 0:
		return false
	var t: Entity = w.get_entity(pick)
	return t != null and t.hp * 100 < w.max_hp(t) * 55 and bot.cast(h, a.id, t)
