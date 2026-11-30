## The red x pinned to the bottom-right corner of the command card, on every
## card that has something to cancel, plus Demolish beside it on a finished
## own building (when the sim has Command.demolish):
##   site            cancel construction (Esc)   refund = cost x cancel_refund %
##   upgrading base  cancel the upgrade          same refund
##   training        cancel the last queued unit (Backspace; queue slots
##                   have their own x / right-click)
##   cocoon          tear it open                full cost back
## Tooltips carry the real refund numbers. A confirm card shows only where
## the worker can be lost, and always for Demolish.
extends HBoxContainer

const Entity = preload("res://sim/entity.gd")
const GameData = preload("res://sim/game_data.gd")
const Orders = preload("res://scripts/orders.gd")
const OrderActions = preload("res://scripts/order_actions.gd")
const ConfirmCard = preload("res://scripts/ui/confirm_card.gd")
const CommandCard = preload("res://scripts/ui/command_card.gd")

const RED := Color("e8473a")
const SIDE := 30.0

var g: Node
var cancel: Button
var demolish: Button
var _frame: Control
var _t := 0.0
## What the x does now: [action, arg] for game_actions, or [] (hidden).
var job: Array = []


static func attach(game: Node) -> Control:
	var c := new()
	c.g = game
	c._frame = game.hud.get_node("%CardFrame")
	game.hud.get_node("Root").add_child(c)
	return c


func _ready() -> void:
	name = "CardCancel"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 4)
	demolish = _button("⚒", "Demolish")
	demolish.pressed.connect(_ask_demolish)
	cancel = _button("✕", "Cancel")
	cancel.pressed.connect(_press_cancel)


func _button(t: String, n: String) -> Button:
	var b := Button.new()
	b.name = n
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(SIDE, SIDE)
	b.add_theme_font_size_override("font_size", 16)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.25, 0.04, 0.03, 0.95)
	sb.border_color = RED
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	b.add_theme_stylebox_override("normal", sb)
	var hov := sb.duplicate()
	hov.bg_color = Color(0.45, 0.08, 0.05, 1.0)
	b.add_theme_stylebox_override("hover", hov)
	b.add_theme_color_override("font_color", Color("ffd8d0"))
	add_child(b)
	return b


func _process(delta: float) -> void:
	_t -= delta
	if _t <= 0.0:
		_t = 0.2
		refresh()
	if _frame != null:
		var r := _frame.get_global_rect()
		position = r.end - size - Vector2(6, 6)


func _building() -> Entity:
	for id in g.selection.active_ids():
		var e: Entity = g.world.get_entity(id)
		if e != null and e.kind == Entity.Kind.BUILDING and e.owner == g.LOCAL_PLAYER:
			return e
	return null


## Picks what the x does from the selection; hides what does not apply.
func refresh() -> void:
	job = []
	var tip := ""
	var b := _building()
	var cost_text := func(c: Dictionary) -> String: return CommandCard.cost_text(c)
	if b != null and b.constructing:
		var what := "upgrade" if b.upgrade_hp > 0 else "construction"
		job = ["cancel_upgrade" if b.upgrade_hp > 0 else "cancel_build", str(b.id)]
		tip = "Cancel %s%s\nRefund: %s" % [what, " (Esc)" if b.upgrade_hp <= 0 else "",
			cost_text.call(OrderActions.build_refund(g.world, b))]
	elif b != null and not b.production.is_empty():
		var last: String = b.production[b.production.size() - 1]
		job = ["cancel_slot", "%d:%d" % [b.id, b.production.size() - 1]]
		tip = "Cancel the last %s in the queue (Backspace)\nRefund: %s" % [g.world.data.units[last].name,
			cost_text.call(g.world.data.units[last].cost)]
	elif not Orders.own_pupae(g.world, g.LOCAL_PLAYER, g.selection.ids).is_empty():
		job = ["cancel_cocoon", ""]
		tip = "Tear the cocoon open: the larva comes back out, the cocoon cost is refunded"
	cancel.visible = not job.is_empty()
	cancel.tooltip_text = tip
	if job.size() > 0 and job[0] == "cancel_slot" and not OrderActions.can_cancel_slot():
		cancel.disabled = true
		cancel.tooltip_text = tip + "\n(Not in this build's rules yet)"
	else:
		cancel.disabled = false
	demolish.visible = b != null and not b.constructing and OrderActions.can_demolish()
	demolish.tooltip_text = "Demolish %s (asks first)%s" % [g.world.data.buildings[b.type_id].name if b != null else "",
		"\nRefund: " + cost_text.call(_demolish_refund(b)) if b != null and not _demolish_refund(b).is_empty() else ""]
	visible = cancel.visible or demolish.visible


func _press_cancel() -> void:
	if job.is_empty():
		return
	if job[0] == "cancel_build":
		g.game_input.extra.cancel_site(g.world.get_entity(int(job[1])))
	else:
		g.actions.dispatch(job[0], job[1])


## Refund on demolish: BuildingDef.demolish_refund % of the cost when the
## data has it (Agent BC's rules), else nothing.
func _demolish_refund(b: Entity) -> Dictionary:
	if b == null:
		return {}
	var d: GameData.BuildingDef = g.world.data.buildings[b.type_id]
	var pct := int(d.get("demolish_refund")) if "demolish_refund" in d else 0
	var out := {}
	if pct > 0:
		for k: String in d.cost:
			out[k] = int(d.cost[k]) * pct / 100
	return out


func _ask_demolish() -> void:
	var b := _building()
	if b == null:
		return
	var refund := _demolish_refund(b)
	ConfirmCard.ask(g.hud, "Demolish your %s? %s" % [g.world.data.buildings[b.type_id].name,
		"You get back " + CommandCard.cost_text(refund) + "." if not refund.is_empty() else "Nothing is refunded."],
		"Demolish", func() -> void: g.actions.dispatch("demolish", str(b.id)))
