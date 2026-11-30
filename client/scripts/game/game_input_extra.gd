## Mouse and key shortcuts for force attack, follow and cancelling, asked by
## game_input.gd before its own handling (true = handled, stop there):
##   A (or Force attack / Ctrl+A) then click an own unit / building  force attack
##   Ctrl+right-click an own unit / building                          force attack
##   F (or Follow) then click a unit                                  follow
##   double right-click a friendly unit (0.3 s)                       the first
##       click's move turns into a follow on the second
##   Esc with an own site selected and nothing else armed             cancel it
##   Backspace with an own building selected                          cancel the
##       last production slot
## The orders themselves are order_actions.gd (the same functions the card
## buttons press).
extends RefCounted

const Entity = preload("res://sim/entity.gd")
const InputMode = preload("res://scripts/ui/input_mode.gd")
const OrderActions = preload("res://scripts/order_actions.gd")
const ConfirmCard = preload("res://scripts/ui/confirm_card.gd")

## Second right-click on the same unit within this many seconds = follow.
const DOUBLE_RIGHT := 0.3

var g: Node
var _last_right_id := -1
var _last_right_time := -10.0


func _init(game: Node) -> void:
	g = game


func _extra() -> OrderActions:
	return g.actions.extra


func _friendly(e: Entity) -> bool:
	return e != null and e.owner >= 0 and e.kind != Entity.Kind.RESOURCE \
		and not g.world.is_hostile(g.LOCAL_PLAYER, e.owner)


func mouse(mb: InputEventMouseButton) -> bool:
	if not mb.pressed or not g.placing.is_empty() or g.ability_input.is_active():
		return false
	var mode: int = g.input_mode.mode
	if mb.button_index == MOUSE_BUTTON_LEFT:
		if mode == InputMode.Mode.FOLLOW_PICK:
			if _extra().follow(g.game_picking._entity_at(mb.position), mb.shift_pressed) and not mb.shift_pressed:
				g._cancel_targeting()
			return true
		if mode == InputMode.Mode.ATTACK_MOVE:
			var t: Entity = g.game_picking._entity_at(mb.position)
			if _friendly(t):
				if _extra().force_attack(t, mb.shift_pressed) and not mb.shift_pressed:
					g._cancel_targeting()
				return true
		return false
	if mb.button_index != MOUSE_BUTTON_RIGHT or mode != InputMode.Mode.NORMAL or not g.selection.is_commandable():
		return false
	var hit: Entity = g.game_picking._entity_at(mb.position)
	if mb.ctrl_pressed and _friendly(hit):
		_extra().force_attack(hit, mb.shift_pressed)
		return true
	var now := Time.get_ticks_msec() / 1000.0
	if hit != null and hit.is_unit() and _friendly(hit) and not g.selection.has(hit.id):
		if hit.id == _last_right_id and now - _last_right_time <= DOUBLE_RIGHT:
			_last_right_id = -1
			_extra().follow(hit, mb.shift_pressed)
			return true
		_last_right_id = hit.id
		_last_right_time = now
	return false


func key(k: InputEventKey) -> bool:
	var code := k.physical_keycode
	if code == KEY_A and k.ctrl_pressed and not k.shift_pressed and g.selection.is_commandable():
		_extra().enter_force_attack()
		return true
	if code == KEY_ESCAPE and _nothing_armed():
		var site := _own_building(true)
		if site != null:
			cancel_site(site)
			return true
	if code == KEY_BACKSPACE:
		var b := _own_building(false)
		if b != null and not b.production.is_empty():
			_extra().cancel_slot(b, b.production.size() - 1)
			return true
	return false


func _nothing_armed() -> bool:
	return g.targeting.is_empty() and g.placing.is_empty() and not g.ability_input.is_active() \
		and g.hud.command_card.page() == "main" \
		and not (g.evolution_view != null and g.evolution_view.is_open()) \
		and not (g.evolve_panel != null and g.evolve_panel.is_open())


## The selected own building (a site when `site`), or null.
func _own_building(site: bool) -> Entity:
	for id in g.selection.active_ids():
		var e: Entity = g.world.get_entity(id)
		if e != null and e.kind == Entity.Kind.BUILDING and e.owner == g.LOCAL_PLAYER and e.constructing == site:
			return e
	return null


## Cancel a site, asking first only when the worker can be lost.
func cancel_site(b: Entity) -> void:
	if OrderActions.worker_at_risk(g.world, b):
		ConfirmCard.ask(g.hud, "Cancel the %s? The worker that became it is lost." % g.world.data.buildings[b.type_id].name,
			"Cancel it", func() -> void: _extra().cancel_construction(b))
	else:
		_extra().cancel_construction(b)
