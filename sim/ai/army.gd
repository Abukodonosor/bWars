## Army decisions (extends army_base.gd): when to defend, attack, retreat,
## creep and harass; see army_base.gd for the states.
extends "army_base.gd"

const Expansion = preload("expansion.gd")

# --- Decisions ---

## Pure: whether to launch a wave (tested). Powers are summed unit powers.
static func should_attack(my_power: int, army_supply: int, enemy_est: int, attack_ratio_pct: int,
		min_supply: int, maxed: bool) -> bool:
	if maxed and army_supply > 0:
		return true
	if army_supply < min_supply:
		return false
	return my_power * 100 >= enemy_est * attack_ratio_pct


## Attack ratio in percent after patience and day/night.
func attack_ratio_pct() -> int:
	var p: Dictionary = bot.personality
	var pct := int(roundf(float(p["attack_ratio"]) * 100.0))
	var over: int = bot.seconds() - int(p["patience_seconds"])
	if over > 0:
		pct = pct * maxi(55, 100 - over / 60 * 10) / 100
	return pct * daynight_pct() / 100


## 80 when it is the army's time of day, 125 when it is the wrong one.
func daynight_pct() -> int:
	var dn = bot.world.get("day_night")
	if dn == null or not dn.get("enabled"):
		return 100
	var night := 0
	var day := 0
	for u: Entity in members():
		var ud: GameData.UnitDef = bot.unit_def(u)
		if ud.has_tag("nocturnal"):
			night += ud.supply
		elif ud.has_tag("diurnal"):
			day += ud.supply
	if night == day:
		return 100
	var nocturnal := night > day
	return 80 if nocturnal == bot.is_night() else 125


func think() -> void:
	var w = bot.world
	var army := members()
	_clean()
	_engaged = false
	var centre := _centre(army)
	if not army.is_empty():
		var tmp: Array = []
		bot.snap.hostiles_near(centre, FIGHT_RADIUS, tmp, false, true)
		_engaged = not tmp.is_empty()
	var threats := _base_threats()
	if not threats.is_empty():
		if _threat_since < 0:
			_threat_since = w.tick
			_raids += 1
			bot.economy.tower_bonus = mini(2, _raids / 3)
		if w.tick - _threat_since >= int(bot.difficulty["reaction_ticks"]):
			_defend(threats, army)
			_run_harass()
			return
	else:
		_threat_since = -1
		_defenders.clear()
		if state == "defend":
			_set_state("rally")
	match state:
		"attack":
			_attack(army, centre)
		"retreat":
			if w.tick - _state_tick > RETREAT_TICKS:
				_set_state("rally")
			else:
				_send(army, bot.terrain.rally, false)
		"creep":
			_creep(army, centre)
		_:
			_rally(army)
	_run_harass()


func _base_threats() -> Array[Entity]:
	var out: Array[Entity] = []
	var seen := {}
	var tmp: Array = []
	for b: Entity in bot.snap.buildings:
		tmp.clear()
		bot.snap.hostiles_near(b.position, BASE_RADIUS, tmp, false, true)
		for h: Entity in tmp:
			if not seen.has(h.id) and h.kind == Entity.Kind.UNIT:
				# Sleeping or guarding creeps that never come close are no raid.
				if h.owner < 0 and h.attack_target < 0 and Fixed.dist(h.position, b.position) > BASE_RADIUS / 2:
					continue
				seen[h.id] = true
				out.append(h)
	return out


## Moves units toward `dest` (attack-move unless `fight` is false), skipping
## those already fighting or already on their way there.
func _rally(army: Array[Entity]) -> void:
	_send(army, bot.terrain.rally)
	if not bool(bot.difficulty["attacks"]):
		return
	var my_power := Metrics.group_power(bot.world, army)
	var supply := army_supply(army)
	var est := maxi(bot.perception.enemy_army_power(), bot.seconds() * BLIND_POWER_PER_SECOND)
	var maxed: bool = bot.snap.supply_used >= bot.world.max_supply - 4
	if should_attack(my_power, supply, est, attack_ratio_pct(), int(bot.personality["min_attack_supply"]), maxed) \
			or Expansion.wave_due(bot, _state_tick, supply):
		_wave_supply = supply
		target = _attack_target(_centre(army))
		_set_state("attack")
		bot.last_action = "Attacking with %d supply" % supply
		_send(army, target)
		return
	# Clear a camp: asked for by the economy, or for hero XP.
	var camp: Variant = _clear_target
	if camp == null and bool(bot.personality["creep"]):
		camp = _weak_camp(my_power)
	if camp != null and _camp_power_at(camp) * 160 <= my_power * 100 and supply >= 6:
		target = camp
		_set_state("creep")
		_send(army, target)


func _weak_camp(my_power: int) -> Variant:
	var home: Vector2i = bot.start
	for c: Dictionary in bot.perception.creep_camps():
		if Fixed.dist(c["pos"], home) <= 55 * Fixed.SCALE and int(c["power"]) * 160 <= my_power * 100:
			return c["pos"]
	return null


func _creep(army: Array[Entity], centre: Vector2i) -> void:
	if _camp_power_at(target) <= 0 and Fixed.dist(centre, target) <= 10 * Fixed.SCALE:
		_clear_target = null
		_set_state("rally")
		return
	if _losing(army, centre) or bot.world.tick - _state_tick > 90 * Fixed.TICK_RATE:
		_clear_target = null
		_set_state("retreat")
		_send(army, bot.terrain.rally, false)
		return
	_send(army, target)


func _defend(threats: Array[Entity], army: Array[Entity]) -> void:
	var sum := Vector2i.ZERO
	for t in threats:
		sum += t.position
	var where: Vector2i = sum / threats.size()
	target = where
	_set_state("defend")
	_send(army, where)
	# Outmatched near the town hall: pull workers (not on Easy).
	if int(bot.difficulty["micro_ticks"]) <= 0:
		return
	var threat_power := Metrics.group_power(bot.world, threats)
	var near_power := 0
	for u in army:
		if Fixed.dist(u.position, where) <= 20 * Fixed.SCALE:
			near_power += Metrics.entity_power(bot.world, u)
	if threat_power * 100 > near_power * 120 and Fixed.dist(where, bot.snap.main_base(bot.world, bot.start)) <= BASE_RADIUS:
		var pull: Array[Entity] = []
		for u: Entity in bot.economy.pick_workers(6, where):
			if Fixed.dist(u.position, where) <= 12 * Fixed.SCALE:
				pull.append(u)
				_defenders[u.id] = true
				bot.economy.borrow(u, bot.world.tick + 10 * Fixed.TICK_RATE)
		if not pull.is_empty():
			bot.attack_move(pull, where)


func _attack(army: Array[Entity], centre: Vector2i) -> void:
	if army.is_empty():
		_set_state("rally")
		return
	var supply := army_supply(army)
	if bool(bot.difficulty["attacks"]) and int(bot.difficulty["micro_ticks"]) > 0:
		if _losing(army, centre) or (supply * 100 < _wave_supply * 35 and _engaged):
			_set_state("retreat")
			bot.last_action = "Retreating"
			_send(army, bot.terrain.rally, false)
			return
	# Waves that dwindled away without a fight come home to regroup.
	if supply * 100 < _wave_supply * 30 and not _engaged:
		_set_state("rally")
		return
	var t := _attack_target(centre)
	if t != target:
		target = t
	_send(army, target)


## Whether the fight around the army is lost: own power near the centre
## under the personality's retreat ratio of the hostiles there.
# --- Harass squad ---

func _run_harass() -> void:
	if not bool(bot.personality["harass"]) or not bool(bot.difficulty["attacks"]):
		return
	var w = bot.world
	if _harass.is_empty():
		if w.tick < _harass_next or army_supply(members()) < 10:
			return
		var fast: Array = []
		for u: Entity in bot.snap.fighters:
			if bot.snap.role.get(u.id, "") == "melee" and not _reserved.has(u.id) and not _retreating.has(u.id):
				fast.append([-u.speed, u.id, u])
		fast.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
		_harass_start_hp = 0
		for i in mini(HARASS_SIZE, fast.size()):
			var u: Entity = fast[i][2]
			_harass[u.id] = true
			_harass_start_hp += u.hp
		if _harass.size() < 2:
			_harass.clear()
			return
	var squad: Array[Entity] = []
	var hp := 0
	for id: int in _harass:
		var u: Entity = w.get_entity(id)
		if u != null and bot.commandable(u):
			squad.append(u)
			hp += u.hp
	var centre := _centre(squad)
	var tmp: Array = []
	bot.snap.hostiles_near(centre, FIGHT_RADIUS, tmp, true, true)
	var danger := 0
	for h: Entity in tmp:
		if not bot.perception.units.get(h.id, {}).get("worker", false):
			danger += Metrics.entity_power(w, h)
	if squad.is_empty() or hp * 100 < _harass_start_hp * 50 or danger > Metrics.group_power(w, squad):
		# Done: back home and into the army.
		_send(squad, bot.terrain.rally, false)
		_harass.clear()
		_harass_next = w.tick + HARASS_COOLDOWN
		return
	_send(squad, _harass_target(centre))


## An enemy colony (maps with sites), else enemy workers seen recently, else
## the mining area of the enemy start.
func _harass_target(from: Vector2i) -> Vector2i:
	var colony: Variant = Expansion.enemy_colony(bot, from)
	if colony != null:
		return colony
	var best: Vector2i = bot.enemy_start
	var best_d := 1 << 40
	for id: int in bot.perception.units:
		var rec: Dictionary = bot.perception.units[id]
		if rec["worker"]:
			var d := Fixed.dist(from, rec["pos"])
			if d < best_d:
				best_d = d
				best = rec["pos"]
	if best_d < (1 << 40):
		return best
	for n: Entity in bot.snap.resources:
		if Fixed.dist(n.position, bot.enemy_start) <= 16 * Fixed.SCALE:
			return n.position
	return bot.enemy_start


## Watchdog: an army with nothing to do picks an objective (attack now).
func force_attack(reason: String) -> void:
	if not bool(bot.difficulty["attacks"]) or state == "attack":
		return
	var army := members()
	if army.is_empty():
		return
	_wave_supply = army_supply(army)
	target = _attack_target(_centre(army))
	_set_state("attack")
	bot.last_action = "Attacking (%s) with %d supply" % [reason, _wave_supply]
	_send(army, target)


## Watchdog: an attack that stopped moving gets the next target.
func next_target() -> void:
	_searched[target] = true
	target = _attack_target(_centre(members()))
