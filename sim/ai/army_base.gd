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
## (State, queries and movement helpers; army.gd adds the decisions.)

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


func army_supply(list: Array[Entity]) -> int:
	var n := 0
	for u in list:
		n += (bot.unit_def(u) as GameData.UnitDef).supply
	return n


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


func _camp_power_at(pos: Vector2i) -> int:
	var n := 0
	for c: Dictionary in bot.perception.creep_camps():
		if Fixed.dist(c["pos"], pos) <= 8 * Fixed.SCALE:
			n += int(c["power"])
	return n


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


