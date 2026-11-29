## Ability effects: the targets of each effect, side and air filters, and
## applying one effect (sim/abilities.gd).
extends RefCounted

const Abilities = preload("res://sim/abilities.gd")
const Fixed = preload("res://sim/fixed.gd")
const GameData = preload("res://sim/game_data.gd")
const Entity = preload("res://sim/entity.gd")

var ax: Abilities


func _init(owner_: Abilities) -> void:
	ax = owner_


## Applies every effect of `a` that fires now (`channel` picks the channel
## ones). Targets come from the effect's "affects" and the ability's radius.
func _apply_effects(caster: Entity, a: GameData.AbilityDef, lvl: int, target: Entity, aim: Vector2i,
		channel: bool) -> void:
	for i in a.effects.size():
		var f: GameData.EffectDef = a.effects[i]
		if f.channel != channel or lvl < f.min_level:
			continue
		match f.type:
			"summon":
				ax.ability_actions._summon(caster, f, lvl, aim if a.needs_point() else caster.position)
				continue
			"spawn_eggs":
				ax.ability_actions._lay_eggs(caster, a, f, lvl, aim if a.needs_point() else caster.position)
				continue
			"dash":
				if target != null:
					ax.ability_actions._dash(caster, target)
				continue
			"burrow":
				ax.ability_actions._burrow(caster, not caster.burrowed)
				continue
			"load":
				if target != null:
					ax.carry.load_unit(caster, target)
				continue
			"unload":
				ax.carry.start_unload(caster, aim if a.needs_point() else caster.position, f.delay_ticks,
					f.at(f.duration_ticks, f.duration_per_level_ticks, lvl))
				continue
			"carry":
				continue
			"barrage":
				# Volley: a cluster of ballistic shells over the ability's radius.
				ax.world.combat.launch_barrage(caster, aim if a.needs_point() else caster.position,
					f.at(f.count, f.count_per_level, lvl), f.at(f.amount, f.amount_per_level, lvl), a.radius,
					f.splash, f.speed)
				continue
			"heal_zone":
				var at: Vector2i = aim if a.needs_point() else caster.position
				var per_sec: int = f.at(f.dps_milli_per_tick, f.dps_per_level_milli_per_tick, lvl) * Fixed.TICK_RATE / 1000
				ax.zones.append({"owner": caster.owner, "source": caster.id, "pos": at, "radius": a.radius,
					"per_pulse": per_sec, "ticks": f.at(f.duration_ticks, f.duration_per_level_ticks, lvl),
					"ability": a.id, "filter": a.target_filter})
				ax.world._event("heal_zone_started", {"source": caster.id, "pos": at, "radius": a.radius,
					"ability": a.id, "ticks": f.at(f.duration_ticks, f.duration_per_level_ticks, lvl)})
				continue
		for t in _targets(caster, a, f, target, aim):
			_apply_one(caster, a, i, f, lvl, t, aim)


func _targets(caster: Entity, a: GameData.AbilityDef, f: GameData.EffectDef, target: Entity,
		aim: Vector2i) -> Array[Entity]:
	var out: Array[Entity] = []
	if f.affects == "self":
		out.append(caster)
		return out
	if a.radius <= 0:
		if target != null and _passes_filter(caster, target, a.target_filter, f.affects):
			out.append(target)
		elif target == null and a.target == "self" and f.affects != "enemy":
			out.append(caster)
		return out
	var center: Vector2i = aim if a.needs_point() else (target.position if target != null else caster.position)
	for e: Entity in ax.world.entities():
		if e.alive and e.is_unit() and Fixed.dist(e.position, center) <= a.radius + e.radius \
				and _passes_filter(caster, e, a.target_filter, f.affects) \
				and _area_reaches(caster, e, a.target_filter):
			out.append(e)
	return out


## Whether `t` is a valid target for `caster` given affects and data filter
## tags ("ground" / "air" limit layers; "ally" / "enemy" also via affects).
func _passes_filter(caster: Entity, t: Entity, filter: Array[String], affects: String) -> bool:
	if t == null or not t.alive or t.hidden or t.burrowed:
		return false
	if not t.is_unit():
		# Repair: own finished buildings, only for abilities that list "structure".
		return t.kind == Entity.Kind.BUILDING and filter.has("structure") and not t.constructing \
			and t.owner == caster.owner and affects != "enemy"
	var ally: bool = ax.world.allied(t.owner, caster.owner)
	if not ally and ax.world.data.is_invulnerable_unit(t.type_id):
		return false
	match affects:
		"enemy":
			if ally:
				return false
		"ally":
			if not ally:
				return false
	if filter.has("ground") and not filter.has("air") and t.air:
		return false
	if filter.has("air") and not filter.has("ground") and not t.air:
		return false
	# "diurnal" / "nocturnal" in a filter limit the effect to bugs with that tag.
	for tag: String in Abilities.CIRCADIAN_TAGS:
		if filter.has(tag) and not (ax.world.data.units[t.type_id] as GameData.UnitDef).has_tag(tag):
			return false
	return true


## Area effects (radius, auras, bursts, ground effects) reach enemy flyers
## only when the ability's filter names "air": a pool, a stomp or a burst on
## the ground does not touch a bee overhead. Allies (heals, buffs) are always
## reached, and single-target spells follow the filter alone.
func _area_reaches(caster: Entity, t: Entity, filter: Array[String]) -> bool:
	return not t.air or ax.world.allied(caster.owner, t.owner) or filter.has("air")


## The side an ability's unit target must be on, from its first effect.
func _main_affects(a: GameData.AbilityDef) -> String:
	if a.target_filter.has("ally"):
		return "ally"
	if a.target_filter.has("enemy"):
		return "enemy"
	for f in a.effects:
		if f.affects != "self":
			return f.affects
	return "any"


func _apply_one(caster: Entity, a: GameData.AbilityDef, index: int, f: GameData.EffectDef, lvl: int,
		t: Entity, center: Vector2i) -> void:
	match f.type:
		"damage":
			ax.ability_actions.deal_damage(caster, t, f.at(f.amount, f.amount_per_level, lvl), a.id)
		"heal":
			ax.ability_heal.heal(caster, t, f.at(f.amount, f.amount_per_level, lvl), a.id)
		"mana":
			var s := ax._state(t)
			s.mana_milli = mini(ax.max_mana(t) * 1000, s.mana_milli + f.at(f.amount, f.amount_per_level, lvl) * 1000)
		"knockback":
			ax.ability_actions._knockback(t, center if a.radius > 0 else caster.position, f.distance)
		"taunt":
			ax.taunt.cast(caster, a.id, f, maxi(1, f.at(f.duration_ticks, f.duration_per_level_ticks, lvl)), t)
		"attach":
			ax.attach.cast(caster, a.id, f, t)
		"plague":
			ax.plague.add(caster, t, f.params, a.id)
		"cleanse":
			ax.plague.cleanse(t)
			ax.attach.cleanse(t)
		"aggro_pull":
			# Taunt-lite: enemies that cannot hit the flyer still chase it.
			ax.taunt.cast(caster, a.id, f, maxi(1, f.at(f.duration_ticks, f.duration_per_level_ticks, lvl)), t, true)
		"stat_mod", "dot", "hot", "stun", "root", "ground_flyer", "reveal", "stealth":
			var ticks := f.at(f.duration_ticks, f.duration_per_level_ticks, lvl)
			if a.is_aura():
				ticks = Abilities.AURA_LINGER_TICKS
			elif a.toggle and ticks <= 0:
				ticks = -1
			elif ticks <= 0:
				return
			var key := ax.ability_actions._buff_key(a.id, index)
			if a.is_aura() and not f.stacks and t.ability_state != null \
					and ax.ability_actions._refresh_aura(t.ability_state, key, caster, f, lvl, ticks):
				return
			var b := Abilities.Buff.new()
			b.key = key
			b.ability_id = a.id
			b.type = f.type
			b.stat = f.stat
			b.mul_delta = f.at(f.mul_pct, f.mul_per_level_pct, lvl) - 100
			b.add_milli = f.at(f.add_milli, f.add_per_level_milli, lvl)
			b.dot_milli = f.at(f.dps_milli_per_tick, f.dps_per_level_milli_per_tick, lvl)
			b.ticks_left = ticks
			b.source_id = caster.id
			b.level = lvl
			ax.ability_actions._add_buff(t, b, f)
			if f.type == "stun":
				# A stun interrupts both a spell windup and an attack windup.
				ax.world.combat.cancel_windup(t)
				if t.order == Entity.Order.CAST:
					ax.world._clear_order(t)
