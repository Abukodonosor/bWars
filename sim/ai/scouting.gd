## Scouting: one worker goes to look at the enemy base early (at the
## personality's scout_supply), circles it and comes home; on difficulties
## with re-scouting, another trip checks the enemy base and the expansion
## sites whenever the bot's picture of the enemy is old. What it sees goes
## into Perception's memory like everything else.
extends RefCounted

const Fixed = preload("../fixed.gd")
const Entity = preload("../entity.gd")

const ARRIVE := 3 * Fixed.SCALE
const CIRCLE := 9 * Fixed.SCALE
const RESCOUT_TICKS := 100 * Fixed.TICK_RATE
## A trip that takes longer than this is given up (stuck, or chased).
const TRIP_TICKS := 90 * Fixed.TICK_RATE

var _bot_ref: WeakRef
var bot:
	get:
		return _bot_ref.get_ref()
var scout_id := -1
var _route: Array[Vector2i] = []
var _leg := 0
var _trip_start := 0
var _trips := 0
var _last_trip_end := 0


func _init(b) -> void:
	_bot_ref = weakref(b)


func think() -> void:
	var w = bot.world
	if scout_id >= 0:
		_follow()
		return
	if not bool(bot.difficulty["attacks"]) and not bool(bot.difficulty["scouting"]):
		return
	if _trips == 0:
		if bot.snap.supply_used >= int(bot.personality["scout_supply"]):
			_send(_opening_route())
	elif bool(bot.difficulty["scouting"]) and w.tick - _last_trip_end > RESCOUT_TICKS \
			and w.tick - bot.perception.last_new_building_tick > RESCOUT_TICKS and bot.army.state != "attack":
		_send(_rescout_route())


## Around the enemy start (four points), then home.
func _opening_route() -> Array[Vector2i]:
	var e: Vector2i = bot.enemy_start
	var route: Array[Vector2i] = [e]
	for off: Vector2i in [Vector2i(CIRCLE, 0), Vector2i(0, CIRCLE), Vector2i(-CIRCLE, 0), Vector2i(0, -CIRCLE)]:
		route.append(e + off)
	route.append(bot.start)
	return route


## Expansion sites, the enemy start, then home.
func _rescout_route() -> Array[Vector2i]:
	var route: Array[Vector2i] = []
	for c: Dictionary in bot.economy.expansions:
		route.append(c["pos"])
	route.append(bot.enemy_start)
	route.append(bot.start)
	return route


func _send(route: Array[Vector2i]) -> void:
	var ws: Array[Entity] = bot.economy.pick_workers(1, route[0])
	if ws.is_empty():
		return
	var u := ws[0]
	scout_id = u.id
	_route = route
	_leg = 0
	_trip_start = bot.world.tick
	_trips += 1
	bot.economy.borrow(u, bot.world.tick + TRIP_TICKS)
	bot.move([u], _route[0])
	bot.last_action = "Scouting"


func _follow() -> void:
	var w = bot.world
	var u: Entity = w.get_entity(scout_id)
	if u == null or not bot.commandable(u) or w.tick - _trip_start > TRIP_TICKS:
		_finish()
		return
	if Fixed.dist(u.position, _route[_leg]) <= ARRIVE or u.order == Entity.Order.IDLE:
		_leg += 1
		if _leg >= _route.size():
			_finish()
			return
		bot.move([u], _route[_leg])


func _finish() -> void:
	bot.economy.borrowed.erase(scout_id)
	scout_id = -1
	_last_trip_end = bot.world.tick
