## Army manager (strategy): where the army is and what it is doing.
##   rally   - waits at the defensive rally point (a choke, Terrain);
##   defend  - goes for anything hostile near the bases: enemy armies, neutral
##             raids, roaming creeps; pulls workers when outmatched, and asks
##             the economy for towers after repeated raids;
##   attack  - a wave, once army power beats the enemy army it has seen by
##             the personality's ratio (eased by patience, day/night for
##             nocturnal or diurnal armies, and always when supply is maxed);
##   retreat - falls back to the rally point when a fight turns bad;
##   creep   - clears a neutral camp (hero XP, or an expansion's guards).
## A harass squad (Harasser personality) raids enemy workers on its own.
## Moves go to units that are not already fighting or heading there, so the
## army never cancels its own attacks.
extends RefCounted

const Fixed = preload("../fixed.gd")
const GameData = preload("../game_data.gd")
const Entity = preload("../entity.gd")
const Metrics = preload("metrics.gd")

const BASE_RADIUS := 14 * Fixed.SCALE
## Radius for "who is in this fight" around the army centre.
const FIGHT_RADIUS := 16 * Fixed.SCALE
## A unit already ordered within this of the destination is left alone.
const SAME_DEST := 4 * Fixed.SCALE
const RETREAT_TICKS := 12 * Fixed.TICK_RATE
const HARASS_SIZE := 4
const HARASS_COOLDOWN := 60 * Fixed.TICK_RATE
## Guess of enemy army power per game second while nothing has been seen.
const BLIND_POWER_PER_SECOND := 2

var _bot_ref: WeakRef
var bot:
	get:
		return _bot_ref.get_ref()
var state := "rally"
var target := Vector2i.ZERO
var _state_tick := 0
var _threat_since := -1
var _raids := 0
var _wave_supply := 0
var _retreating: Dictionary = {}
var _defenders: Dictionary = {}
var _harass: Dictionary = {}
var _harass_start_hp := 0
var _harass_next := 0
var _clear_target: Variant = null
var _searched: Dictionary = {}
var _engaged := false
var _reserved: Dictionary = {}


func _init(b) -> void:
	_bot_ref = weakref(b)


# --- Queries for the other managers ---

func in_combat() -> bool:
	return _engaged


func harassing() -> bool:
	return not _harass.is_empty() and state != "attack"


func is_retreating(u: Entity) -> bool:
	return _retreating.has(u.id)


func retreat_tick(u: Entity) -> int:
	return int(_retreating.get(u.id, 0))


func start_retreat(u: Entity) -> void:
	_retreating[u.id] = bot.world.tick


func end_retreat(u: Entity) -> void:
	_retreating.erase(u.id)
	if state == "attack" or state == "defend" or state == "creep":
		bot.attack_move([u], target)


func is_defender(u: Entity) -> bool:
	return _defenders.has(u.id)


## Units the scout or another job holds (not moved by the army).
func is_reserved(u: Entity) -> bool:
	return _reserved.has(u.id)


func reserve(u: Entity) -> void:
	_reserved[u.id] = true


func release(u: Entity) -> void:
	_reserved.erase(u.id)
	_harass.erase(u.id)


## The economy wants a camp cleared (an expansion's guards).
func request_clear(pos: Vector2i) -> void:
	if _clear_target == null:
		_clear_target = pos


## Army units: fighters and heroes, minus reserved ones and the harass squad.
func members() -> Array[Entity]:
	var out: Array[Entity] = []
	for u: Entity in bot.snap.fighters:
		if not _reserved.has(u.id) and not _harass.has(u.id):
			out.append(u)
	for h: Entity in bot.snap.heroes:
		out.append(h)
	return out


## Everyone micro looks after: the army, the harass squad, pulled workers.
func fight_units() -> Array[Entity]:
	var out: Array[Entity] = []
	for u: Entity in bot.snap.fighters:
		if not _reserved.has(u.id):
			out.append(u)
	for h: Entity in bot.snap.heroes:
		out.append(h)
	for u: Entity in bot.snap.workers:
		if _defenders.has(u.id):
			out.append(u)
	return out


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


func army_supply(list: Array[Entity]) -> int:
	var n := 0
	for u in list:
		n += (bot.unit_def(u) as GameData.UnitDef).supply
	return n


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


func _set_state(s: String) -> void:
	if s != state:
		state = s
		_state_tick = bot.world.tick
		bot.last_action = "Army: %s" % s


func _clean() -> void:
	for d: Dictionary in [_retreating, _defenders, _harass, _reserved]:
		for id: int in d.keys():
			if bot.world.get_entity(id) == null:
				d.erase(id)


func _centre(list: Array[Entity]) -> Vector2i:
	if list.is_empty():
		return bot.terrain.rally
	var sum := Vector2i.ZERO
	for u in list:
		sum += u.position
	return sum / list.size()


## Hostile units near any own building.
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
func _send(list: Array[Entity], dest: Vector2i, fight := true) -> void:
	var go: Array[Entity] = []
	for u in list:
		if _retreating.has(u.id) or not bot.commandable(u):
			continue
		if u.windup_timer > 0 or u.order == Entity.Order.CAST:
			continue
		if fight and u.attack_target >= 0 and bot.world.get_entity(u.attack_target) != null:
			continue
		var moving := u.order == Entity.Order.ATTACK_MOVE or u.order == Entity.Order.MOVE
		if moving and Fixed.dist(u.target_pos, dest) <= SAME_DEST and (u.order == Entity.Order.ATTACK_MOVE) == fight:
			continue
		if u.order == Entity.Order.IDLE and Fixed.dist(u.position, dest) <= SAME_DEST:
			continue
		go.append(u)
	if go.is_empty():
		return
	var far := Fixed.dist(_centre(go), dest) > 20 * Fixed.SCALE
	if fight:
		bot.attack_move(go, dest, far)
	else:
		bot.move(go, dest, false)


func _rally(army: Array[Entity]) -> void:
	_send(army, bot.terrain.rally)
	if not bool(bot.difficulty["attacks"]):
		return
	var my_power := Metrics.group_power(bot.world, army)
	var supply := army_supply(army)
	var est := maxi(bot.perception.enemy_army_power(), bot.seconds() * BLIND_POWER_PER_SECOND)
	var maxed: bool = bot.snap.supply_used >= bot.world.max_supply - 4
	if should_attack(my_power, supply, est, attack_ratio_pct(), int(bot.personality["min_attack_supply"]), maxed):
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


func _camp_power_at(pos: Vector2i) -> int:
	var n := 0
	for c: Dictionary in bot.perception.creep_camps():
		if Fixed.dist(c["pos"], pos) <= 8 * Fixed.SCALE:
			n += int(c["power"])
	return n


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
func _losing(army: Array[Entity], centre: Vector2i) -> bool:
	var mine := 0
	for u in army:
		if Fixed.dist(u.position, centre) <= FIGHT_RADIUS:
			mine += Metrics.entity_power(bot.world, u)
	var tmp: Array = []
	bot.snap.hostiles_near(centre, FIGHT_RADIUS, tmp)
	var theirs := Metrics.group_power(bot.world, tmp)
	var ratio := int(roundf(float(bot.personality["retreat_ratio"]) * 100.0))
	return theirs > 0 and mine * 100 < theirs * ratio


## Nearest known enemy building; the enemy start until it is seen empty;
## then expansion sites in turn.
func _attack_target(from: Vector2i) -> Vector2i:
	var known: Array[Dictionary] = bot.perception.known_buildings_by_distance(from)
	if not known.is_empty():
		return known[0]["pos"]
	var start: Vector2i = bot.enemy_start
	if not _searched.has(start):
		if bot.perception.sees(start) and Fixed.dist(from, start) <= 8 * Fixed.SCALE:
			_searched[start] = true
		else:
			return start
	for c: Dictionary in bot.economy.expansions:
		var pos: Vector2i = c["pos"]
		if _searched.has(pos):
			continue
		if Fixed.dist(from, pos) <= 8 * Fixed.SCALE:
			_searched[pos] = true
			continue
		return pos
	# Everything searched: start over.
	_searched.clear()
	return start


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


## Enemy workers seen recently, else the mining area of the enemy start.
func _harass_target(from: Vector2i) -> Vector2i:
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
