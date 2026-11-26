## Micro's casting half (extends micro_score.gd): healer play and unit /
## hero ability use. micro.gd extends this with the per-pass unit control.
extends "micro_score.gd"

var _bot_ref: WeakRef
var bot:
	get:
		return _bot_ref.get_ref()
## Ability id -> class (see classify), cached.
var _ability_class: Dictionary = {}
var _tmp: Array = []


func _init(b) -> void:
	_bot_ref = weakref(b)


# --- Healers ---

func _threat_reaches(t: Entity, u: Entity) -> bool:
	var td: GameData.UnitDef = bot.world.data.units.get(t.type_id)
	var reach := (td.attack_range if td != null else 0) + t.radius + u.radius + 3 * Fixed.SCALE
	return Fixed.dist(t.position, u.position) <= reach



func _healer(u: Entity, members: Array[Entity], threat: Entity) -> void:
	var w = bot.world
	# Flee melee that reaches the healer: back toward the rally point.
	if threat != null and _threat_reaches(threat, u) and Fixed.dist(threat.position, u.position) <= 2 * Fixed.SCALE:
		bot.move([u], u.position + bot.toward(threat.position, u.position, 3 * Fixed.SCALE))
		return
	for ab: String in w.abilities.abilities_of(u):
		var a: GameData.AbilityDef = w.data.abilities.get(ab)
		var cls := _class_of(a)
		if cls != "heal_unit" or w.abilities.cooldown_left(u, ab) > 0:
			continue
		var allies: Array = []
		for m in members:
			allies.append({"id": m.id, "hp": m.hp, "max_hp": w.max_hp(m), "hero": w.heroes.is_hero(m),
				"in_range": Fixed.dist(m.position, u.position) <= a.range + u.radius + m.radius + 2 * Fixed.SCALE})
		var pick := healer_pick(allies)
		if pick >= 0 and bot.cast(u, ab, w.get_entity(pick)):
			return
	# Stay a little behind the most wounded ally near the front.
	var worst: Entity = null
	var worst_pct := 101
	for m in members:
		var pct: int = m.hp * 100 / maxi(1, w.max_hp(m))
		if m != u and pct < worst_pct and Fixed.dist(m.position, u.position) <= 14 * Fixed.SCALE:
			worst_pct = pct
			worst = m
	if worst != null and worst_pct < 90 and Fixed.dist(worst.position, u.position) > 4 * Fixed.SCALE \
			and u.order != Entity.Order.MOVE:
		bot.move([u], worst.position + bot.toward(worst.position, bot.terrain.rally, 2 * Fixed.SCALE))


# --- Abilities ---

func _class_of(a: GameData.AbilityDef) -> String:
	if a == null:
		return ""
	if not _ability_class.has(a.id):
		_ability_class[a.id] = classify(a)
	return _ability_class[a.id]


## Casts one of a unit's abilities if a good use exists now. True if cast.
func _cast_unit_abilities(u: Entity, hostiles: Array) -> bool:
	var w = bot.world
	for ab: String in w.abilities.abilities_of(u):
		var a: GameData.AbilityDef = w.data.abilities.get(ab)
		if a == null or (a.autocast and w.abilities.autocast_on(u, ab)):
			continue
		if w.abilities.cooldown_left(u, ab) > 0 or not w.abilities.ready_error(u, ab).is_empty():
			continue
		if use_ability(u, a, hostiles):
			return true
	return false


## Picks a target for ability `a` and casts it. Shared by units and heroes.
func use_ability(u: Entity, a: GameData.AbilityDef, hostiles: Array, min_cluster := 3) -> bool:
	var w = bot.world
	var cls := _class_of(a)
	var reach := a.range + 2 * Fixed.SCALE
	match cls:
		"disable_unit", "nuke_unit":
			var best: Entity = null
			var best_s := -1
			for h: Entity in hostiles:
				if h.kind != Entity.Kind.UNIT or Fixed.dist(u.position, h.position) > reach + h.radius:
					continue
				if not w.abilities.cast_error(u, a.id, h).is_empty():
					continue
				if cls == "disable_unit" and (w.abilities.is_stunned(h) or w.abilities.is_rooted(h)):
					continue
				var hd: GameData.UnitDef = w.data.units[h.type_id]
				var s := target_score(Metrics.dps_milli(hd), AiData.role_of(hd), Metrics.ehp(h.hp, hd.armor),
					20000, Fixed.dist(u.position, h.position))
				if s > best_s:
					best_s = s
					best = h
			return best != null and bot.cast(u, a.id, best)
		"aoe_point":
			var pts: Array = []
			for h: Entity in hostiles:
				if h.kind == Entity.Kind.UNIT and Fixed.dist(u.position, h.position) <= reach + a.radius:
					pts.append(h.position)
			var c: Variant = best_cluster(pts, maxi(a.radius, Fixed.SCALE), min_cluster)
			return c != null and bot.cast(u, a.id, null, c)
		"summon_point":
			var near := _nearest_unit(u, hostiles)
			if near == null or Fixed.dist(near.position, u.position) > 10 * Fixed.SCALE:
				return false
			return bot.cast(u, a.id, null, u.position + bot.toward(u.position, near.position, mini(a.range, 3 * Fixed.SCALE)))
		"self_aoe":
			var n := 0
			for h: Entity in hostiles:
				if h.kind == Entity.Kind.UNIT and Fixed.dist(u.position, h.position) <= a.radius + h.radius:
					n += 1
			return n >= min_cluster and bot.cast(u, a.id)
		"self_buff":
			var n := 0
			for h: Entity in hostiles:
				if h.kind == Entity.Kind.UNIT and Fixed.dist(u.position, h.position) <= 8 * Fixed.SCALE:
					n += 1
			return n >= min_cluster and bot.cast(u, a.id)
		"heal_point":
			return false  # autocast handles heal zones
	return false


func _nearest_unit(u: Entity, list: Array) -> Entity:
	var best: Entity = null
	var best_d := 1 << 40
	for h: Entity in list:
		if h.kind != Entity.Kind.UNIT:
			continue
		var dd := Fixed.dist(u.position, h.position)
		if dd < best_d:
			best_d = dd
			best = h
	return best
