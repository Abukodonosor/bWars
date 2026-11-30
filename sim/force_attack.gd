## Force attack on friendlies (docs/FORCE_ATTACK.md).
##
## is_hostile() stays the filter everywhere: auto-acquire, attack-move,
## splash, abilities and the bot never hit friendlies. The one exception is an
## explicit ATTACK order sent with force = true (Command.attack(..., force =
## true)) against the player's own unit or building, or an ally's when the
## match option allow_ally_attack is on. Such an order is remembered here
## (unit -> target ids) and World.can_attack accepts that pair only while the
## unit's current order is that ATTACK, so any other order ends it.
## Kills of own (or allied) entities give no XP, bounty, loot or combo:
## the "died" event carries killer -1 and friendly_fire true.
extends RefCounted

const Entity = preload("entity.gd")
const StateHash = preload("state_hash.gd")

var _world_ref: WeakRef
## unit id -> {target id: true}
var forced: Dictionary = {}


func _init(owner_world) -> void:
	_world_ref = weakref(owner_world)


## May `attacker` be ordered to attack `target` with this force flag?
## Hostile targets need no force (the normal rules apply); friendly ones need
## force, and allies also need the match option allow_ally_attack.
func can_force_attack(attacker: Entity, target: Entity, force: bool) -> bool:
	var w = _world_ref.get_ref()
	if not force or attacker == null or target == null or not target.alive or attacker == target:
		return false
	if target.kind == Entity.Kind.RESOURCE or target.owner < 0 or attacker.owner < 0:
		return false
	if target.owner == attacker.owner:
		return true
	return w.allied(attacker.owner, target.owner) and w.rules.allow_ally_attack


## The attacker side of World.can_attack, without the hostility rule.
func order_ok(u: Entity, t: Entity) -> bool:
	var w = _world_ref.get_ref()
	if u == null or not u.alive or u.hidden or u.burrowed or u.constructing:
		return false
	var ad = w.data.attack_def(u.type_id)
	return ad != null and w.combat.can_damage(u.owner, ad, t, true)


## Remembers a forced ATTACK order (World applies the command).
func register(u: Entity, target_id: int) -> void:
	if not forced.has(u.id):
		forced[u.id] = {}
	forced[u.id][target_id] = true


## World.can_attack: the forced pair, while that ATTACK order runs.
func allows(attacker: Entity, target: Entity) -> bool:
	if forced.is_empty() or not forced.has(attacker.id) or not forced[attacker.id].has(target.id):
		return false
	if attacker.order != Entity.Order.ATTACK or attacker.attack_target != target.id:
		return false
	return can_force_attack(attacker, target, true)


## _start_order: a remembered forced ATTACK may start (before the order is set).
func starts(u: Entity, t: Entity) -> bool:
	return t != null and forced.has(u.id) and forced[u.id].has(t.id) and can_force_attack(u, t, true) and order_ok(u, t)


## A projectile already in flight from a forced attack still lands.
func allows_projectile(attacker_id: int, target: Entity) -> bool:
	var a: Entity = _world_ref.get_ref().get_entity(attacker_id)
	return a != null and a.alive and target != null and allows(a, target)


## Killer id for the "died" event: -1 for a friendly kill (no credit).
func credit(killer_id: int, victim: Entity) -> int:
	if killer_id < 0:
		return killer_id
	var k: Entity = _world_ref.get_ref().get_entity(killer_id)
	if k == null or k.owner < 0 or victim.owner < 0:
		return killer_id
	var w = _world_ref.get_ref()
	return -1 if k.owner == victim.owner or w.allied(k.owner, victim.owner) else killer_id


## Drops entries of units no longer on a forced attack (once a second).
func prune() -> void:
	if forced.is_empty():
		return
	var w = _world_ref.get_ref()
	for uid: int in forced.keys():
		var u: Entity = w.get_entity(uid)
		if u == null or not u.alive or (u.order != Entity.Order.ATTACK and u.queue.is_empty()):
			forced.erase(uid)


func hash_into(h: StateHash) -> void:
	var ids := forced.keys()
	ids.sort()
	for uid: int in ids:
		h.add_int(uid)
		var ts: Array = (forced[uid] as Dictionary).keys()
		ts.sort()
		for t: int in ts:
			h.add_int(t)
