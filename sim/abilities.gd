## Deterministic ability system: casting (approach -> windup -> effect ->
## optional channel), mana and cooldowns, buffs with duration and stacking
## rules, auras, on-attack passives, eggs, summons, toggles and autocast.
##
## Ability kinds in data map onto the classic cast types:
##   kind target + target unit   -> target_unit
##   kind target + target point  -> target_ground (radius > 0 = area)
##   kind target + target self   -> no_target (radius > 0 = around the caster)
##   toggle: true                -> toggle (flips at once, keeps the current order)
##   kind aura                   -> passive aura for allies in radius
##   kind passive, on_attack     -> applied to whatever the unit hits
## A cast is an order (Entity.Order.CAST), so any new order during the windup
## cancels it for free (no mana, no cooldown) and shift queues casts like any
## other order. Every step emits events for the client (see API in docs/ABILITIES.md).
##
## Stacking: a buff's key is "<ability>#<effect index>". The same key refreshes
## the duration (a higher rank replaces a lower one) unless the effect says
## "stacks", then up to max_stacks copies run side by side. Different keys
## always combine: percent deltas add up (+40% and +20% = +60%), flat adds sum.
extends "abilities/abilities_rules.gd"

## Runs once per step after every unit has acted (world.step): buffs and
## damage over time, regen, summon life, on-attack passives, auras, eggs,
## autocast, then XP and hero death from this tick's deaths, then revives.
func tick() -> void:
	# One WeakRef lookup instead of one per `world.` (hot path).
	var w = world
	var events_before: int = w.events.size()
	_mark_damaged(events_before)
	_decay_heal_state()
	var heroes_d: Dictionary = w.data.heroes
	for e: Entity in _live_stateful().duplicate():
		if e.alive and e.ability_state != null and not _quiet(e, heroes_d):
			_tick_state(e)
	taunt.tick()
	attach.tick()
	plague.tick()
	_on_attack_passives(events_before)
	_auras()
	_hatch_eggs()
	_pulse_zones()
	_autocast()
	_on_death_passives(0)
	OnKill.fire(self, w, 0)
	carry.tick()
	ignition.tick(0)
	for ev: Dictionary in w.events:
		if ev["type"] == "died":
			var victim: Entity = w._by_id.get(ev["id"])
			var killer: Entity = w._by_id.get(ev["killer"])
			if victim != null:
				w.heroes.on_death(victim, killer.owner if killer != null else -1)
	w.heroes.tick()
	for e: Entity in _live_stateful():
		if e.alive and e.ability_state != null and e.is_unit():
			# Inlined _derive fast path (no buffs, not a hero, not evolved: the
			# data values, plus the time-of-day bias, which is 0 for most units).
			if e.ability_state.buffs.is_empty() and not heroes_d.has(e.type_id) and e.evolution == null:
				var ud: GameData.UnitDef = _def_of(e)
				e.speed = ud.speed * (100 + w.day_night.stat_pct(e, "speed")) / 100
				e.air = ud.air
			else:
				_derive(e)


## The entity's UnitDef without a dictionary lookup when its cached def is
## current (hero forms change type_id, so check the id).
func _def_of(e: Entity) -> GameData.UnitDef:
	var d = e.def
	if d != null and d.id == e.type_id:
		return d
	return world.data.units[e.type_id]


## True when _tick_state would change nothing: a non-hero unit with no
## cooldowns, buffs, regen or limited life, and mana already in range.
func _quiet(e: Entity, heroes_d: Dictionary) -> bool:
	var s := e.ability_state
	if not s.cooldowns.is_empty() or not s.buffs.is_empty() or s.life_left != 0 or not e.is_unit():
		return false
	if heroes_d.has(e.type_id) or e.evolution != null:
		return false
	var ud := _def_of(e)
	return ud.mana_regen_milli == 0 and ud.hp_regen_milli == 0 \
		and s.mana_milli >= 0 and s.mana_milli <= ud.mana * 1000


func _tick_state(e: Entity) -> void:
	# One WeakRef lookup instead of one per `world.` (hot path).
	var w = world
	var s := e.ability_state
	if not s.cooldowns.is_empty():
		for k: String in s.cooldowns.keys():
			if s.cooldowns[k] > 0:
				s.cooldowns[k] -= 1
	var dot := 0
	var source := -1
	var hot := 0
	var healer := -1
	for b in (s.buffs.duplicate() if not s.buffs.is_empty() else s.buffs):
		if b.type == "dot":
			dot += b.dot_milli
			source = b.source_id
		elif b.type == "hot":
			hot += b.dot_milli
			healer = b.source_id
		if b.ticks_left > 0:
			b.ticks_left -= 1
			if b.ticks_left == 0:
				s.buffs.erase(b)
				if not def(b.ability_id).is_aura():
					w._event("buff_expired", {"id": e.id, "ability": b.ability_id, "type": b.type})
	if dot > 0:
		if e.evolution != null:
			dot = dot * w.evolution.dot_percent(e) / 100
		s.dot_acc += dot
		var whole := s.dot_acc / 1000
		s.dot_acc -= whole * 1000
		if whole > 0:
			e.hp -= whole
			_last_hit[e.id] = world.tick
			if e.hp <= 0:
				w._kill(e, source)
				return
	if hot > 0:
		s.hot_acc += hot
		var whole_heal := s.hot_acc / 1000
		s.hot_acc -= whole_heal * 1000
		if whole_heal > 0:
			heal(world.get_entity(healer), e, whole_heal, "")
	if not e.is_unit():
		return
	var ud: GameData.UnitDef = w.data.units[e.type_id]
	# Non-heroes: hero stats are just the data (heroes.stats would build the
	# same numbers, allocating every tick), and buff mods are zero without buffs.
	# Evolved units take the same path: traits add regen and HP.
	var hero: bool = w.data.heroes.has(e.type_id) or e.evolution != null
	var hs = w.heroes.stats(e) if hero else null
	var buffed := not s.buffs.is_empty()
	# Time-of-day regen bias (day_night.gd), on top of data, hero and buffs.
	var regen_pct: int = 100 + w.day_night.stat_pct(e, "regen")
	var regen: int = (ud.mana_regen_milli + (hs.mana_regen_milli if hero else 0) \
		+ w.research_sys.unit_mods(e, "mana_regen").y / Fixed.TICK_RATE \
		+ (_mods(e, "mana_regen").y / Fixed.TICK_RATE if buffed else 0)) * regen_pct / 100
	# Energy (workers) refills only while resting: idle or holding position.
	if ud.energy and e.order != Entity.Order.IDLE and e.order != Entity.Order.HOLD:
		regen = 0
	s.mana_milli = clampi(s.mana_milli + regen, 0, (hs.max_mana if hero else ud.mana) * 1000)
	var up_regen: Vector2i = w.research_sys.unit_mods(e, "hp_regen")
	var hp_regen: int = (ud.hp_regen_milli + (hs.hp_regen_milli if hero else 0) + up_regen.y / Fixed.TICK_RATE \
		+ (_mods(e, "hp_regen").y / Fixed.TICK_RATE if buffed else 0)) * regen_pct / 100
	var top: int = hs.max_hp if hero else ud.hp
	var up_hp: Vector2i = w.research_sys.unit_mods(e, "max_hp")
	if up_hp != Vector2i.ZERO:
		top = top * (100 + up_hp.x) / 100 + up_hp.y / 1000
	if hp_regen > 0 and e.hp < top:
		s.hp_acc += hp_regen
		var gain := s.hp_acc / 1000
		s.hp_acc -= gain * 1000
		e.hp = mini(top, e.hp + gain)
	if s.life_left > 0:
		s.life_left -= 1
		if s.life_left == 0:
			w._event("expired", {"id": e.id})
			w._kill(e, -1)


func _auras() -> void:
	# One WeakRef lookup instead of one per `world.` (hot path).
	var w = world
	# Aura sources are heroes and units with aura abilities: both always have
	# ability state (on_spawn), so only stateful entities need looking at.
	for e: Entity in _live_stateful():
		if not e.alive or e.hidden or not e.is_unit():
			continue
		if not w.data.heroes.has(e.type_id) and not _has_aura(e.type_id) and e.evolution == null:
			continue
		# A burning zone's fire replaces its own effect (the slow).
		if ignition.is_burning(e.id):
			continue
		for ab in abilities_of(e):
			var a := def(ab)
			if a == null or not a.is_aura():
				continue
			var lvl := level_of(e, ab)
			if lvl <= 0:
				continue
			var hero_aura: bool = w.heroes.is_hero(e) and (w.data.heroes[e.type_id] as GameData.HeroDef).aura == ab
			var radius: int = a.radius + (w.heroes.aura_radius_bonus(e) if hero_aura else 0)
			for i in a.effects.size():
				var f: GameData.EffectDef = a.effects[i]
				if f.affects == "self":
					# Self-only passives (e.g. a carapace) are auras on the owner alone;
					# below_hp_pct limits one to a wounded owner (a last stand).
					if f.below_hp_pct <= 0 or e.hp * 100 < max_hp(e) * f.below_hp_pct:
						_apply_one(e, a, i, f, lvl, e, e.position)
					continue
				# Candidates from the world's spatial index (only the caster's
				# own units for ally auras). Order does not matter: an aura
				# refresh touches each target on its own and emits no events.
				_near.clear()
				# Any owner: _passes_filter keeps lobby allies in and enemies out.
				w.units_near(e.position, radius, _near, World_ANY_OWNER)
				for t: Entity in _near:
					if t.alive and t.is_unit() and Fixed.dist(t.position, e.position) <= radius \
							and _passes_filter(e, t, a.target_filter, f.affects) \
							and _area_reaches(e, t, a.target_filter):
						_apply_one(e, a, i, f, lvl, t, e.position)


func _has_aura(type_id: String) -> bool:
	var v: Variant = _aura_types.get(type_id)
	if v == null:
		v = false
		for ab in (world.data.units[type_id] as GameData.UnitDef).abilities:
			var a := def(ab)
			if a != null and a.is_aura():
				v = true
		_aura_types[type_id] = v
	return v


func hash_into(h) -> void:
	taunt.hash_into(h)
	attach.hash_into(h)
	plague.hash_into(h)
	for dict: Dictionary in [_fatigue, _last_hit]:
		var keys := dict.keys()
		keys.sort()
		h.add_int(keys.size())
		for k: int in keys:
			h.add_int(k)
			h.add_int(dict[k])
	ignition.hash_into(h)
	carry.hash_into(h)
	h.add_int(zones.size())
	for z in zones:
		h.add_int(z["owner"])
		h.add_int(z["source"])
		h.add_vec(z["pos"])
		h.add_int(z["radius"])
		h.add_int(z["per_pulse"])
		h.add_int(z["ticks"])
		h.add_str(z["ability"])
	h.add_int(eggs.size())
	for egg in eggs:
		h.add_int(egg["owner"])
		h.add_vec(egg["pos"])
		h.add_str(egg["unit"])
		h.add_int(egg["ticks"])
		h.add_int(egg["life"])


# --- Moved to sim/abilities/ (entry points other code calls) ---
