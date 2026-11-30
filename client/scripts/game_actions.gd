## Every command-card action as ONE function, reached the same way by the
## button's `pressed` signal and by its hotkey (command_card.handle_hotkey
## presses the same button), so nothing is keyboard-only. Modes go through
## input_mode.gd; each entry stamps the frame so the click that pressed a
## HUD button is never also taken as a world click (game.gd checks it).
## Checked statically by tools/check_cta.py.
extends RefCounted

const GameData = preload("res://sim/game_data.gd")
const Entity = preload("res://sim/entity.gd")
const Command = preload("res://sim/command.gd")
const Fixed = preload("res://sim/fixed.gd")
const Orders = preload("res://scripts/orders.gd")
const InputMode = preload("res://scripts/ui/input_mode.gd")
const FusionLogic = preload("res://scripts/ui/fusion_logic.gd")
const SurroundOrders = preload("res://scripts/surround_orders.gd")

const ORDER_MODES := {"move": InputMode.Mode.MOVE, "gather": InputMode.Mode.GATHER_PICK,
	"attack": InputMode.Mode.ATTACK_MOVE, "patrol": InputMode.Mode.PATROL}

## The match (game.gd).
var g: Node
## Force attack, follow, cancel and demolish (order_actions.gd).
var extra: RefCounted


func _init(game: Node) -> void:
	g = game
	extra = preload("res://scripts/order_actions.gd").new(game)


## Card button / hotkey -> its one function.
func dispatch(action: String, arg: String) -> void:
	match action:
		"stop":
			g._issue(Orders.stop(g.world, g.LOCAL_PLAYER, g.selection.ids))
		"hold":
			g._issue(Orders.hold(g.world, g.LOCAL_PLAYER, g.selection.ids))
		"surround":
			surround()
		"follow":
			extra.enter_follow_pick()
		"force_attack":
			extra.enter_force_attack()
		"cancel_slot":
			extra.cancel_slot(g.world.get_entity(int(arg.get_slice(":", 0))), int(arg.get_slice(":", 1)))
		"cancel_build":
			extra.cancel_construction(g.world.get_entity(int(arg)))
		"demolish":
			extra.demolish(g.world.get_entity(int(arg)))
		"cancel_cocoon":
			g._issue(Orders.cancel_cocoon(g.world, g.LOCAL_PLAYER, g.selection.ids))
		"burrow", "unburrow":
			g._issue(Orders.burrow(g.world, g.LOCAL_PLAYER, g.selection.ids, action == "burrow"))
		"move", "gather", "attack", "patrol":
			enter_order_target(action)
		"build":
			enter_build_place(arg)
		"mutate":
			enter_mutate_pick(arg)
		"building_mutate":
			mutate_from_building(arg)
		"evolution_tree":
			g.game_ui._toggle_evolution_tree()
		"evolve_panel":
			if g.evolve_panel != null:
				g.evolve_panel.set_open(true)
		"train":
			train(arg)
		"research":
			research(arg)
		"base_upgrade":
			base_upgrade(arg)
		"cancel_upgrade":
			var cancel: Array[Command] = [Command.cancel_build(g.world.tick, g.LOCAL_PLAYER, int(arg))]
			g._issue(cancel)
		"rally", "rally_attack":
			enter_rally(action == "rally_attack")
		"clear_rally":
			clear_rally()


## Surround (U): rings the enemy under the cursor, else the nearest one.
func surround() -> void:
	var t: Entity = SurroundOrders.button_target(g.world, g.LOCAL_PLAYER, g.selection.ids, g.get("_hovered"))
	g._issue(SurroundOrders.surround(g.world, g.LOCAL_PLAYER, g.selection.ids, t, Input.is_key_pressed(KEY_SHIFT)), null, t)
	_stamp()


func _stamp() -> void:
	g._mode_frame = Engine.get_process_frames()


## Move / attack / patrol / gather: the next world click picks the target.
func enter_order_target(action: String) -> void:
	g._cancel_targeting()
	g.input_mode.enter(ORDER_MODES[action])
	_stamp()
	var what: String = {"gather": "resource node", "attack": "enemy or point"}.get(action, "point")
	g.hud.set_targeting("%s: left-click a %s   (Shift queues, right-click or Esc cancels)" % [
		"Attack" if action == "attack" else action.capitalize(), what])


## Building placement: cost first, then the ghost at once under the cursor
## (faded while the cursor is still on the HUD).
func enter_build_place(building_id: String) -> void:
	g._cancel_targeting()
	var def: GameData.BuildingDef = g.world.data.buildings[building_id]
	var short: String = g.hud.command_card.shortfall_text(def.cost)
	if not short.is_empty():
		g.hud.show_error("%s: %s" % [def.name, short])
		return
	g.input_mode.enter_build_place(building_id, def.name)
	_stamp()
	g.ghost.show_for(building_id, Fixed.to_float(def.radius))
	g.ghost.sites.show_for(g.world, building_id)
	g.game_ui._sync_pointer()
	g.game_orders._update_ghost(g._pointer)
	g.hud.set_targeting("Place %s: left-click   (Shift keeps placing, right-click or Esc cancels)" % def.name)


## Mutation (WC3 style): pick the evolution, then click a highlighted
## building that offers it. "id@element" picks an aspect at a fork.
func enter_mutate_pick(arg: String) -> void:
	g._cancel_targeting()
	var parts := arg.split("@")
	var m: GameData.MutationDef = g.world.data.any_mutation(parts[0])
	g._mutate_aspect = parts[1] if parts.size() > 1 else ""
	var what: String = g.game_ui._step_name(m)
	g.input_mode.enter(InputMode.Mode.MUTATE_PICK, parts[0], what)
	_stamp()
	g.hud.set_targeting("%s: left-click your %s   (right-click or Esc cancels)" % [
		what, g.world.data.buildings[m.building].name])


## Spells: called by the spell slot's pressed signal and its hotkey alike
## (ability_bar emits cast_pressed for both).
func enter_ability_target(ability_id: String) -> void:
	g._cancel_targeting()
	var res: Dictionary = g.ability_input.begin(ability_id, g.selection.active_ids(), g._pointer)
	g._issue(res["commands"])
	if str(res["hint"]).is_empty():
		return
	var a: GameData.AbilityDef = g.world.data.abilities[ability_id]
	var heals := a.effects.any(func(f) -> bool: return f.type == "heal")
	g.input_mode.enter(InputMode.Mode.HEAL_TARGET if heals else InputMode.Mode.ABILITY_TARGET, ability_id, a.name)
	_stamp()
	g.hud.set_targeting(res["hint"])


## Rally: the next world click sets (Shift: extends) the route.
func enter_rally(attack: bool) -> void:
	g._cancel_targeting()
	g.input_mode.enter(InputMode.Mode.RALLY_SET, "attack" if attack else "")
	_stamp()
	g.hud.set_targeting("Rally%s: left-click where new units should go   (Shift adds waypoints, Esc cancels)" % [
		" (attack-move)" if attack else ""])


## Shift: 5 at once, Ctrl+Shift: fill the queue (order_actions.train_many).
func train(unit_id: String) -> void:
	extra.train_many(unit_id)


func clear_rally() -> void:
	var ids := Orders.own_buildings(g.world, g.LOCAL_PLAYER, g.selection.ids)
	if ids.is_empty():
		return
	g.world.issue(Command.clear_rally(g.world.tick, g.LOCAL_PLAYER, ids))
	g.hud.show_message("Rally cleared", 1.5)


## Mutation button on a building's card: the nearest suitable worker of the
## player (idle first, then gatherers) walks in.
func mutate_from_building(mutation_id: String) -> void:
	var w = g.world
	var m: GameData.MutationDef = w.data.any_mutation(mutation_id)
	var building: Entity = null
	for id in g.selection.active_ids():
		var e: Entity = w.get_entity(id)
		if e != null and e.kind == Entity.Kind.BUILDING and e.type_id == m.building and not e.constructing:
			building = e
			break
	if building == null:
		return
	if m.is_fusion():
		# Several inputs: the player picks which units go in.
		g.hud.show_message("%s: select them and right-click the %s" % [
			FusionLogic.needs_label(w.data, m), w.data.buildings[m.building].name], 4.0)
		return
	var best: Entity = null
	var best_score := INF
	for e: Entity in w.entities():
		if e.owner != g.LOCAL_PLAYER or not e.is_unit() or e.type_id != m.from_unit or e.mutating or e.hidden:
			continue
		if e.order != Entity.Order.IDLE and e.order != Entity.Order.GATHER:
			continue
		# Idle workers go before gatherers; then the closest.
		var score := Fixed.to_float(Fixed.dist(e.position, building.position)) + (0.0 if e.order == Entity.Order.IDLE else 1000.0)
		if score < best_score:
			best = e
			best_score = score
	if best == null:
		g.hud.show_error("No %s available to mutate" % w.data.units[m.from_unit].name)
		return
	var why: String = g.hud.command_card.shortfall_text(m.cost)
	if not why.is_empty():
		g.hud.show_error(why)
		return
	g._issue(Orders.mutate_at(w, g.LOCAL_PLAYER, [best.id] as Array[int], mutation_id, building), g._ground_under(building), building)
	g.hud.show_message("%s walks into the %s" % [w.data.units[m.from_unit].name, w.data.buildings[m.building].name], 2.0)


## Research card button / hotkey: the next level of `line` at the selected building.
func research(line: String) -> void:
	var b: Entity = preload("res://scripts/ui/research_page.gd").building(g.hud.command_card)
	if b == null:
		return
	var cmds: Array[Command] = [Command.research(g.world.tick, g.LOCAL_PLAYER, b.id, line)]
	g._issue(cmds)


## Base card Upgrade: the nearest own workers (up to the crew) build the next
## base level in place over the selected base.
func base_upgrade(type_id: String) -> void:
	var w = g.world
	var def: GameData.BuildingDef = w.data.buildings.get(type_id)
	var base: Entity = null
	for id in g.selection.ids:
		var e: Entity = w.get_entity(id)
		if e != null and e.kind == Entity.Kind.BUILDING and def != null and e.type_id == def.upgrades_from:
			base = e
	if base == null:
		return
	var workers: Array[Entity] = []
	for e: Entity in w.entities():
		if e.alive and e.owner == g.LOCAL_PLAYER and e.is_unit() and w.data.units[e.type_id].has_tag("builder"):
			workers.append(e)
	workers.sort_custom(func(a: Entity, b: Entity) -> bool:
		return Fixed.dist(a.position, base.position) < Fixed.dist(b.position, base.position))
	var ids: Array[int] = []
	for e in workers.slice(0, maxi(def.workers_required, mini(def.workers_max, 3))):
		ids.append(e.id)
	if ids.is_empty():
		g.hud.show_error("No worker to build the upgrade")
		return
	var cmds: Array[Command] = [Command.build_group(w.tick, g.LOCAL_PLAYER, ids, type_id, base.position)]
	g._issue(cmds, _to_3d(base.position), base)


static func _to_3d(p: Vector2i) -> Vector3:
	return preload("res://scripts/entity_views.gd").to_3d(p)
