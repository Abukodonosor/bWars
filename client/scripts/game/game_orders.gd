## Orders for game.gd: right-click smart commands, targeting and placement
## clicks, rally routes, spell casts, hero picks, and _issue (sends Commands
## and shows where they went).
extends RefCounted

const Game = preload("res://scripts/game.gd")
const GameData = preload("res://sim/game_data.gd")
const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Command = preload("res://sim/command.gd")
const Fixed = preload("res://sim/fixed.gd")
const Selection = preload("res://scripts/selection.gd")
const Orders = preload("res://scripts/orders.gd")
const OrderPaths = preload("res://scripts/order_paths.gd")
const RouteEdit = preload("res://scripts/route_edit.gd")
const BuildingNotes = preload("res://scripts/ui/building_notes.gd")
const EntityViews = preload("res://scripts/entity_views.gd")
const Placement = preload("res://scripts/placement.gd")
const AbilityInput = preload("res://scripts/ability_input.gd")
const TargetRings = preload("res://scripts/target_rings.gd")
const HoverInfo = preload("res://scripts/hover_info.gd")
const InputMode = preload("res://scripts/ui/input_mode.gd")
const EvolutionLogic = preload("res://scripts/ui/evolution_logic.gd")

const ATTACK_COLOR := Color("ff4a3a")

## The match (game.gd).
var g: Node3D

var world: World:
	get: return g.world
var selection: Selection:
	get: return g.selection
var input_mode: InputMode:
	get: return g.input_mode
var targeting: String:
	get: return g.targeting
var targeting_arg: String:
	get: return g.targeting_arg
var placing: String:
	get: return g.placing
var _mutate_aspect: String:
	get: return g._mutate_aspect
	set(value): g._mutate_aspect = value
var target_rings: Node3D:
	get: return g.target_rings
var _picker: RefCounted:
	get: return g.game_picking._picker
	set(value): g.game_picking._picker = value
var camera_rig: Node3D:
	get: return g.camera_rig
var views: Node3D:
	get: return g.views
var hud: CanvasLayer:
	get: return g.hud
var ghost: Node3D:
	get: return g.ghost
var ability_input: AbilityInput:
	get: return g.ability_input


func _init(game: Node3D) -> void:
	g = game


func _right_click(screen_pos: Vector2, shift: bool) -> void:
	var target: Entity = g.game_picking._entity_at(screen_pos)
	# A selected unit standing in a building's doorway must not steal the
	# right-click that feeds the selection into that building.
	if target != null and selection.has(target.id):
		var behind: Entity = _picker.at(screen_pos, g.get_viewport().get_visible_rect(), selection.ids)
		if behind != null and behind.kind == Entity.Kind.BUILDING:
			target = behind
	var ground: Variant = camera_rig.screen_to_ground(screen_pos)
	if target != null and ground != null:
		# Mark the target itself, not the ground behind its silhouette.
		ground = g.game_picking._ground_under(target)
	_smart_command(target, ground, shift)


func _smart_command(target: Entity, ground: Variant, shift := false) -> void:
	if ground == null:
		return
	if not selection.is_commandable():
		_set_rally(ground, target, shift)
		return
	_issue(Orders.smart(world, Game.LOCAL_PLAYER, selection.ids, target, g._fp3(ground), shift), ground, target)


## Rally for the selected own buildings (right-click, or Rally then
## click): Shift appends a waypoint to the route, otherwise it replaces it.
## `kind` "" picks from the target: resource -> gather, own unit -> follow,
## else move; "attack" makes an attack-move point.
func _set_rally(at: Vector3, target: Entity = null, shift := false, kind := "") -> void:
	var cmds := Orders.rally(world, Game.LOCAL_PLAYER, selection.ids, target, g._fp3(at), shift, kind)
	if cmds.is_empty():
		return
	for c in cmds:
		world.issue(c)
	var k: String = cmds[0].rally[0]["kind"]
	var col: Color = OrderPaths.COLORS.get(k, Color("ffcf5a"))
	if target != null and k != "move" and k != "attack":
		target_rings.on_target(target, col)
	else:
		target_rings.on_ground(at, col)
	hud.show_message("Rally %s%s" % ["waypoint added" if shift else "point set",
		": new workers gather there" if k == "gather" else ""], 1.5)


## Ctrl+click on a waypoint marker removes that waypoint. True if one was hit.
func _remove_route_mark(screen_pos: Vector2) -> bool:
	var cam: Camera3D = camera_rig.camera
	for m: Dictionary in hud.health_bars.route_marks:
		var at: Vector3 = m["at"]
		if cam.is_position_behind(at) or cam.unproject_position(at).distance_to(screen_pos) > 14.0:
			continue
		var e := world.get_entity(m["id"])
		var cmds := RouteEdit.without(world, Game.LOCAL_PLAYER, e, m["n"])
		if cmds.is_empty():
			hud.show_error("That step cannot be removed")
		else:
			for c in cmds:
				world.issue(c)
			hud.show_message("Waypoint %d removed" % m["n"], 1.5)
		return true
	return false


func _resolve_target(target: Entity, ground: Variant, shift := false) -> void:
	if ground == null:
		return
	match targeting:
		"move":
			_issue(Orders.move(world, Game.LOCAL_PLAYER, selection.ids, g._fp3(ground), shift), ground)
		"attack":
			# Only hostiles become an Attack order; a friendly (own or allied)
			# click is an attack-move to the ground under it.
			var hostile := target != null and world.is_hostile(Game.LOCAL_PLAYER, target.owner)
			var hit := Orders.attack(world, Game.LOCAL_PLAYER, selection.ids, target, shift) if hostile else ([] as Array[Command])
			if not hit.is_empty():
				_issue(hit, g.game_picking._ground_under(target), target)
			else:
				var at: Vector3 = g.game_picking._ground_under(target) if target != null else ground
				_issue(Orders.attack_move(world, Game.LOCAL_PLAYER, selection.ids, g._fp3(at), shift), at)
		"patrol":
			_issue(Orders.patrol(world, Game.LOCAL_PLAYER, selection.ids, g._fp3(ground), shift), ground)
		"rally":
			_set_rally(g.game_picking._ground_under(target) if target != null else ground, target, shift, input_mode.arg)
		"gather":
			var cmds := Orders.gather(world, Game.LOCAL_PLAYER, selection.ids, target, shift)
			if cmds.is_empty():
				# WC3 keeps the cursor armed after an invalid target.
				hud.show_error("Must target a resource node")
				return
			_issue(cmds, g.game_picking._ground_under(target), target)
		"mutate":
			var m: GameData.MutationDef = world.data.any_mutation(targeting_arg)
			var cmds := Orders.mutate_at(world, Game.LOCAL_PLAYER, selection.active_ids(), targeting_arg, target, shift,
				_mutate_aspect)
			if cmds.is_empty():
				hud.show_error("Must target your finished %s" % world.data.buildings[m.building].name)
				return
			var why: String = hud.command_card.shortfall_text(
				world.mutation_rules.cost_for(world.get_entity(cmds[0].unit_ids[0]), m))
			if not why.is_empty():
				# The sim would refuse at the door; say so now, in red.
				hud.show_error(why)
				return
			_issue(cmds, g.game_picking._ground_under(target), target)
	# SC2: holding shift keeps the targeting cursor for the next waypoint.
	if not shift:
		_cancel_targeting()


func _place_building(screen_pos: Vector2, shift: bool) -> void:
	var ground: Variant = camera_rig.screen_to_ground(screen_pos)
	if ground == null:
		return
	var reason := Placement.check(world, Game.LOCAL_PLAYER, placing, ground)
	if not reason.is_empty():
		hud.show_error("Can't build there: %s" % reason)
		return
	var site: Vector3 = Placement.snap(ground)
	var cmds := Orders.build(world, Game.LOCAL_PLAYER, selection.active_ids(), placing, Placement.to_fixed(site), shift)
	if cmds.is_empty():
		hud.show_error("No selected worker can build that")
		return
	_issue(cmds, site)
	var def: GameData.BuildingDef = world.data.buildings[placing]
	var sent := Orders.crew_of(cmds)
	if sent < def.workers_required:
		hud.show_error("%s needs %d workers (%d assigned): right-click the site with %d more" % [def.name,
			def.workers_required, sent, def.workers_required - sent])
	if not shift:
		_cancel_targeting()


func _update_ghost(screen_pos: Vector2) -> void:
	var ground: Variant = camera_rig.screen_to_ground(screen_pos)
	if ground == null:
		ghost.visible = false
		return
	ghost.visible = true
	var site := Placement.snap(ground)
	site.y = EntityViews.ground_y(site.x, site.z)
	ghost.update(site, Placement.check(world, Game.LOCAL_PLAYER, placing, ground).is_empty(), hud.is_over_hud(screen_pos))


## The armed mode is always visible: its card button lights up, a label
## follows the cursor, mutation targets glow.
func _on_mode_changed(_mode: int, _arg: String) -> void:
	hud.command_card.active_action = input_mode.button_action()
	hud.command_card.refresh()
	hud.health_bars.mode_label = input_mode.label()
	# Placing: a second line under the ghost's caption says what it is for.
	if not placing.is_empty():
		hud.health_bars.mode_label += "\n" + BuildingNotes.placement_note(world, placing)
	views.highlight_ids = _mutation_targets() if input_mode.mode == InputMode.Mode.MUTATE_PICK else ([] as Array[int])
	views.highlight_color = HoverInfo.FRIEND_COLOR


## Own finished buildings that offer the armed mutation.
func _mutation_targets() -> Array[int]:
	var out: Array[int] = []
	out.assign(EvolutionLogic.pick_targets(world, Game.LOCAL_PLAYER, selection.active_ids(), input_mode.arg))
	return out


func _cancel_targeting() -> void:
	input_mode.cancel()
	_mutate_aspect = ""
	if ability_input != null:
		ability_input.cancel()
	if ghost != null:
		ghost.hide_ghost()
	hud.set_targeting("")


## Sends the commands and shows where they went (target_rings.gd): on a
## target a ring shrinks onto it (enemy red, friendly green, resource
## yellow), on the ground one expands (move green, attack-move red).
func _issue(cmds: Array[Command], ground: Variant = null, target: Entity = null) -> void:
	if g.match_end.locked:   # out of the match: watching only
		return
	g.actions.extra.on_issued(cmds)
	for c in cmds:
		world.issue(c)
	if cmds.is_empty():
		return
	var hostile := cmds.any(func(c: Command) -> bool:
		return c.type == Command.Type.ATTACK or c.type == Command.Type.ATTACK_MOVE)
	if target != null:
		var col := TargetRings.ENEMY if hostile else (TargetRings.RESOURCE if target.kind == Entity.Kind.RESOURCE
			else TargetRings.FRIEND)
		target_rings.on_target(target, col)
	elif ground != null:
		target_rings.on_ground(ground, ATTACK_COLOR if hostile else Game.MOVE_COLOR)


func _resolve_ability(target: Entity, ground: Variant, shift: bool) -> void:
	var cmds := ability_input.resolve(target, ground, shift)
	if cmds.is_empty():
		hud.show_message("Invalid target")
		return
	for c in cmds:
		world.issue(c)
	# The area preview collapses onto the target, in the spell's colour.
	var a: GameData.AbilityDef = world.data.abilities.get(input_mode.arg)
	if a != null:
		var col: Color = hud.ability_bar._color_for(a)
		var area := Fixed.to_float(a.radius)
		if target != null:
			target_rings.on_target(target, col, area)
		elif ground != null:
			target_rings.on_point(ground, maxf(area, 1.5), 0.4, col)
	if not ability_input.is_active():
		_cancel_targeting()


func _select_hero(id: int, focus: bool) -> void:
	var e := world.get_entity(id)
	if e == null:
		return
	selection.click(e, false)
	# Clicking an avatar selects and centres on the hero (user rule); F-keys
	# centre on a second press.
	if focus:
		g.game_input._focus_on_selection()
