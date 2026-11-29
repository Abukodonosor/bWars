## Bot ring play (docs/SURROUND.md), called from micro.gd each micro pass:
##   - escape: a unit whose ring coverage passed bot_escape_percent (but is
##     not locked yet) walks back toward its friends;
##   - surround: with bot_min_melee melee units near an isolated valuable
##     enemy (a worker away from its buildings, siege, a healer, a hero),
##     those melee units get one Surround order on it.
extends RefCounted

const Fixed = preload("../fixed.gd")
const GameData = preload("../game_data.gd")
const Entity = preload("../entity.gd")
const AiData = preload("ai_data.gd")
const Surround = preload("../surround.gd")

const SEARCH := 8 * Fixed.SCALE
## A worker this far from every building of its owner counts as away from base.
const BASE_REACH := 12 * Fixed.SCALE
const VALUABLE := ["worker", "siege", "healer", "hero"]

var _bot_ref: WeakRef
var bot:
	get:
		return _bot_ref.get_ref()
var _tmp: Array = []


func _init(b) -> void:
	_bot_ref = weakref(b)


## True when it sent `u` away from a closing ring (micro skips it then).
func escape(u: Entity, members: Array[Entity]) -> bool:
	var w = bot.world
	if u.encircled or u.air or u.encircle_pct < w.encircle.bot_escape_pct or u.order == Entity.Order.MOVE:
		return false
	var c := Vector2i.ZERO
	var n := 0
	for m in members:
		if m != u and Fixed.dist(m.position, u.position) <= SEARCH * 2:
			c += m.position
			n += 1
	if n == 0:
		return false
	return bot.move([u], c / n)


## Returns the ids it ordered (micro leaves them alone this pass).
func run(members: Array[Entity]) -> Dictionary:
	var w = bot.world
	var need: int = w.encircle.bot_min_melee
	var done := {}
	var free: Array[Entity] = []
	for u in members:
		if str(bot.snap.role.get(u.id, "")) == "melee" and not Surround.is_ring_order(u.order) \
				and u.windup_timer == 0 and not u.air:
			free.append(u)
	if free.size() < need:
		return done
	for u in free:
		if done.has(u.id) or bot.budget() <= 0:
			continue
		_tmp.clear()
		bot.snap.hostiles_near(u.position, SEARCH, _tmp, true, true)
		var t := _pick(_tmp)
		if t == null:
			continue
		var squad: Array = []
		for m in free:
			if not done.has(m.id) and w.can_attack(m, t) and Fixed.dist(m.position, t.position) <= SEARCH:
				squad.append(m)
		if squad.size() < need:
			continue
		if bot.surround(squad, t):
			for m: Entity in squad:
				done[m.id] = true
	return done


## The most valuable isolated target in `list` (lowest id on ties), or null.
func _pick(list: Array) -> Entity:
	var w = bot.world
	var best: Entity = null
	var best_rank := 99
	for e: Entity in list:
		if e.air or e.burrowed or e.hidden or e.encircled:
			continue
		var role := AiData.role_of(w.data.units.get(e.type_id))
		var rank := VALUABLE.find(role)
		if rank < 0 or not isolated(e) or role == "worker" and _near_base(e):
			continue
		if rank < best_rank or rank == best_rank and e.id < best.id:
			best = e
			best_rank = rank
	return best


## No unit of its own side within the rules' isolation radius.
func isolated(e: Entity) -> bool:
	var w = bot.world
	var near: Array = []
	w.units_near(e.position, w.encircle.isolation_radius, near)
	for n: Entity in near:
		if n != e and n.alive and not n.hidden and w.allied(n.owner, e.owner) \
				and Fixed.dist(n.position, e.position) <= w.encircle.isolation_radius:
			return false
	return true


func _near_base(e: Entity) -> bool:
	for b: Entity in bot.snap.enemy_buildings:
		if b.owner == e.owner and Fixed.dist(b.position, e.position) <= BASE_REACH:
			return true
	return false
