## Ability cast orders: order checks, starting a cast, wind-up, firing and
## a cleared cast (sim/abilities.gd).
extends RefCounted

const Abilities = preload("res://sim/abilities.gd")
const Fixed = preload("res://sim/fixed.gd")
const GameData = preload("res://sim/game_data.gd")
const Entity = preload("res://sim/entity.gd")
const AbilityState = preload("res://sim/ability_state.gd")

var ax: Abilities


func _init(owner_: Abilities) -> void:
	ax = owner_


## Validation for a CAST order record (world._order_from).
func order_error(cmd, u: Entity) -> String:
	return ax.cast_error(u, cmd.ability_id, ax.world.get_entity(cmd.target_id), not cmd.queued)


## Starts a CAST order; false when it can no longer happen (target gone).
func start_cast(u: Entity, q: Entity.QueuedOrder) -> bool:
	var a := ax.def(q.ability_id)
	if a == null:
		return false
	if a.needs_unit() and ax.world.get_entity(q.target_id) == null:
		return false
	u.order = Entity.Order.CAST
	u.ability_id = q.ability_id
	u.target_id = q.target_id
	u.target_pos = q.target_pos
	var s := ax._state(u)
	s.cast_phase = AbilityState.CastPhase.APPROACH
	s.cast_timer = 0
	s.channel_elapsed = 0
	return true


## world._clear_order calls this while the order is still CAST: a new order
## (or Stop, or a stun) during windup or channel interrupts the cast.
func on_cast_cleared(u: Entity) -> void:
	var s := u.ability_state
	if s == null:
		return
	match s.cast_phase:
		AbilityState.CastPhase.WINDUP:
			ax.world._event("cast_cancelled", {"id": u.id, "ability": u.ability_id})
		AbilityState.CastPhase.CHANNEL:
			ax.world._event("channel_interrupted", {"id": u.id, "ability": u.ability_id})
	s.cast_phase = AbilityState.CastPhase.NONE
	s.cast_timer = 0
	u.ability_id = ""


func update_cast(u: Entity) -> void:
	var a := ax.def(u.ability_id)
	var s := u.ability_state
	var target: Entity = ax.world.get_entity(u.target_id) if a.needs_unit() else null
	if a.needs_unit() and (target == null or target.hidden or not ax.world.vision.can_see(u.owner, target)):
		ax.world._clear_order(u)
		return
	var aim: Vector2i = target.position if target != null else u.target_pos
	match s.cast_phase:
		AbilityState.CastPhase.APPROACH:
			if a.kind == "target" and a.target != "self":
				var reach := a.range + u.radius + (target.radius if target != null else 0)
				if Fixed.dist(u.position, aim) > reach:
					ax.world._step_unit(u, aim, u.target_id)
					return
			var reason := ax.ready_error(u, a.id)
			if not reason.is_empty():
				ax.world._reject_unit(u, reason)
				ax.world._clear_order(u)
				return
			s.cast_phase = AbilityState.CastPhase.WINDUP
			s.cast_timer = a.cast_ticks
			ax.world._event("cast_started", {"id": u.id, "ability": a.id, "target": u.target_id,
				"pos": aim, "ticks": a.cast_ticks})
			if a.cast_ticks > 0:
				return
			_finish_windup(u, a, target, aim)
		AbilityState.CastPhase.WINDUP:
			s.cast_timer -= 1
			if s.cast_timer <= 0:
				_finish_windup(u, a, target, aim)
		AbilityState.CastPhase.CHANNEL:
			s.cast_timer -= 1
			s.channel_elapsed += 1
			if s.channel_elapsed % a.channel_interval_ticks == 0:
				ax.ability_effects._apply_effects(u, a, ax.level_of(u, a.id), target, aim, true)
				ax.world._event("channel_tick", {"id": u.id, "ability": a.id, "pos": aim})
			if s.cast_timer <= 0:
				s.cast_phase = AbilityState.CastPhase.NONE
				ax.world._event("channel_finished", {"id": u.id, "ability": a.id})
				ax.world._clear_order(u)


## The effect point: pay, start the cooldown, apply, then channel or finish.
func _finish_windup(u: Entity, a: GameData.AbilityDef, target: Entity, aim: Vector2i) -> void:
	var s := u.ability_state
	var reason := ax.ready_error(u, a.id)
	if not reason.is_empty():
		ax.world._reject_unit(u, reason)
		s.cast_phase = AbilityState.CastPhase.NONE
		ax.world._clear_order(u)
		return
	_fire(u, a, target, aim)
	if a.channel_ticks > 0:
		s.cast_phase = AbilityState.CastPhase.CHANNEL
		s.cast_timer = a.channel_ticks
		s.channel_elapsed = 0
		return
	s.cast_phase = AbilityState.CastPhase.NONE
	ax.world._clear_order(u)


func _fire(u: Entity, a: GameData.AbilityDef, target: Entity, aim: Vector2i) -> void:
	var s := ax._state(u)
	var lvl := ax.level_of(u, a.id)
	s.mana_milli -= a.mana_at(lvl) * 1000
	ax.world._pay(u.owner, a.cost)
	s.cooldowns[a.id] = ax.cooldown_total(u, a.id)
	ax.world._event("ability_cast", {"id": u.id, "player": u.owner, "ability": a.id, "level": lvl,
		"target": target.id if target != null else -1, "pos": aim, "radius": a.radius})
	ax.ability_heal._heal_vfx_event(u, a, lvl, target, aim)
	ax.ability_effects._apply_effects(u, a, lvl, target, aim, false)
