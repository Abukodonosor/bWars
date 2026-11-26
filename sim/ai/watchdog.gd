## Idle watchdog: the bot must never stand still. Every CHECK_TICKS it logs a
## heartbeat and fixes whatever is idle:
##   - workers idle twice in a row are sent to the nearest field;
##   - money floating with nothing being made is spent (worker, any fighter
##     it can make, or the most wanted building);
##   - an army waiting past the personality's first_attack_seconds (or with
##     a big army) attacks;
##   - an attack that has not moved for a while takes the next target.
## Only Commands, like everything else, so it cannot break rules either.
extends RefCounted

const Fixed = preload("../fixed.gd")
const GameData = preload("../game_data.gd")
const Entity = preload("../entity.gd")
const Metrics = preload("metrics.gd")

const CHECK_TICKS := 5 * Fixed.TICK_RATE
const FLOAT_MINERALS := 350
const FLOAT_FOOD := 200
## An attacking army whose centre moved less than this in STUCK_CHECKS
## checks is stuck.
const STUCK_DIST := 3 * Fixed.SCALE
const STUCK_CHECKS := 6

var _bot_ref: WeakRef
var bot:
	get:
		return _bot_ref.get_ref()
var _idle_seen: Dictionary = {}
var _last_centre := Vector2i.ZERO
var _still := 0
## What the watchdog had to fix (tests, the log).
var kicks := {"workers": 0, "spend": 0, "attack": 0, "retarget": 0}


func _init(b) -> void:
	_bot_ref = weakref(b)


func check() -> void:
	_heartbeat()
	_idle_workers()
	_floating_money()
	_army_objective()


func _heartbeat() -> void:
	if not bot.debug_log.enabled:
		return
	var s = bot.snap
	var idle := 0
	for u: Entity in s.workers:
		if u.order == Entity.Order.IDLE:
			idle += 1
	bot.debug_log.add(bot.world.tick, "beat", "food %d minerals %d supply %d/%d workers %d (idle %d) army %d state %s step %s jobs %d" % [
		bot.bank("food"), bot.bank("minerals"), s.supply_used, s.supply_cap, s.workers.size(), idle,
		s.fighters.size() + s.heroes.size(), bot.army.state, str(bot.economy.current_step().get("build", "-")),
		bot.jobs_of_kind("build").size() + bot.jobs_of_kind("mutate").size()])


func _idle_workers() -> void:
	var seen := {}
	for u: Entity in bot.snap.workers:
		if u.order != Entity.Order.IDLE or not bot.economy.is_free(u):
			continue
		seen[u.id] = true
		if not _idle_seen.has(u.id) or bot.budget() <= 0:
			continue
		var field: Array[Entity] = bot.economy.nearest_field(u.position)
		for n in field:
			if (bot.unit_def(u) as GameData.UnitDef).can_gather(n.resource_kind) and bot.gather(u, n):
				kicks["workers"] += 1
				bot.debug_log.add(bot.world.tick, "watchdog", "idle worker %d sent to %s" % [u.id, n.resource_kind])
				break
	_idle_seen = seen


func _making_something() -> bool:
	for b: Entity in bot.snap.buildings:
		if not b.production.is_empty():
			return true
	return not bot.snap.mutating.is_empty() or not bot.jobs_of_kind("mutate").is_empty() \
		or not bot.jobs_of_kind("build").is_empty() or not bot.snap.sites.is_empty()


func _floating_money() -> void:
	if bot.available("minerals", true) < FLOAT_MINERALS or bot.available("food", true) < FLOAT_FOOD:
		return
	if _making_something():
		return
	kicks["spend"] += 1
	bot.debug_log.add(bot.world.tick, "watchdog", "money floating with nothing in production: spending")
	bot.soft_reserve.clear()
	if bot.production.spend_any():
		return
	bot.economy.build_anything()


func _army_objective() -> void:
	var army = bot.army
	var list: Array[Entity] = army.members()
	if list.is_empty():
		_still = 0
		return
	var supply: int = army.army_supply(list)
	var p: Dictionary = bot.personality
	if army.state == "rally" or army.state == "creep":
		var due: bool = bot.seconds() >= int(p.get("first_attack_seconds", 420))
		var big: bool = supply >= int(p["min_attack_supply"]) * 2
		if (due and supply >= mini(8, int(p["min_attack_supply"]))) or big:
			kicks["attack"] += 1
			army.force_attack("first attack due" if due else "big army waiting")
		_still = 0
		return
	if army.state != "attack" or army.in_combat():
		_still = 0
		return
	var centre: Vector2i = army._centre(list)
	if Fixed.dist(centre, _last_centre) < STUCK_DIST:
		_still += 1
	else:
		_still = 0
	_last_centre = centre
	if _still >= STUCK_CHECKS:
		_still = 0
		kicks["retarget"] += 1
		bot.debug_log.add(bot.world.tick, "watchdog", "attack stalled: next target")
		army.next_target()
