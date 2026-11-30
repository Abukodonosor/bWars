## Picking for game.gd: the entity under a screen or world point, the entities
## in a box or on screen, and the HUD's selection, tile and minimap callbacks.
extends RefCounted

const Game = preload("res://scripts/game.gd")
const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Fixed = preload("res://sim/fixed.gd")
const Selection = preload("res://scripts/selection.gd")
const EntityPicker = preload("res://scripts/entity_picker.gd")
const EntityViews = preload("res://scripts/entity_views.gd")
const AbilityInput = preload("res://scripts/ability_input.gd")
const InputMode = preload("res://scripts/ui/input_mode.gd")

## The match (game.gd).
var g: Node3D

## Screen point -> entity (entity_picker.gd); built on first use.
var _picker: RefCounted
var world: World:
	get: return g.world
var selection: Selection:
	get: return g.selection
var input_mode: InputMode:
	get: return g.input_mode
var targeting: String:
	get: return g.targeting
var camera_rig: Node3D:
	get: return g.camera_rig
var views: Node3D:
	get: return g.views
var hud: CanvasLayer:
	get: return g.hud
var ability_input: AbilityInput:
	get: return g.ability_input


func _init(game: Node3D) -> void:
	g = game


func _ground_under(e: Entity) -> Vector3:
	var p: Variant = views.interpolated_position(e.id)
	return p if p != null else EntityViews.to_3d(e.position)


## Entity drawn under the cursor. Picks in screen space against each
## entity's silhouette (its footprint plus model height), because the camera
## is angled: a click on a tall building's roof or a unit's back hits the
## ground well behind it. Units win over buildings they stand in front of.
func _entity_at(screen_pos: Vector2) -> Entity:
	if _picker == null:
		_picker = EntityPicker.new(world, views, camera_rig)
	return _picker.at(screen_pos, g.get_viewport().get_visible_rect())


## Entity whose footprint (plus `slack`) contains the point, preferring the one
## the point is most centred on so small units win over big buildings behind.
func _entity_at_world(p: Vector2, slack: float) -> Entity:
	var best: Entity = null
	var best_score := INF
	for e in world.entities():
		if e.hidden or views.is_fogged(e.id):
			continue
		var pos: Vector3 = views.interpolated_position(e.id) if views.interpolated_position(e.id) != null \
			else EntityViews.to_3d(e.position)
		var reach := Fixed.to_float(e.radius) + slack
		var d := p.distance_to(Vector2(pos.x, pos.z))
		if d <= reach and d / reach < best_score:
			best = e
			best_score = d / reach
	return best


func _entities_in_rect(rect: Rect2) -> Array[Entity]:
	var out: Array[Entity] = []
	var cam: Camera3D = camera_rig.camera
	for e in world.entities():
		var pos: Variant = views.interpolated_position(e.id)
		if e.hidden or pos == null or cam.is_position_behind(pos):
			continue
		if rect.has_point(cam.unproject_position(pos)):
			out.append(e)
	return out


func _on_screen_entities() -> Array[Entity]:
	var vp := g.get_viewport().get_visible_rect()
	var out: Array[Entity] = []
	for e in _entities_in_rect(vp):
		if not hud.is_over_hud(camera_rig.camera.unproject_position(views.interpolated_position(e.id))):
			out.append(e)
	return out


func _on_selection_changed() -> void:
	# Rally is a building's mode; everything else needs units to order.
	if not input_mode.is_normal() and input_mode.mode != InputMode.Mode.RALLY_SET and not selection.is_commandable():
		g.game_orders._cancel_targeting()
	hud.set_selection(selection.ids, selection.active_ids())


## Grid tile (one unit or a grouped type): click keeps that type, Shift
## drops it, Ctrl takes every one of that type on screen.
func _on_tile_clicked(ids: Array[int], shift: bool, ctrl: bool) -> void:
	var e := world.get_entity(ids[0]) if not ids.is_empty() else null
	if e == null:
		return
	if ctrl:
		selection.select_same_type(e, _on_screen_entities(), false)
	elif shift:
		selection.drop(ids)
	elif ids.size() == 1:
		# A unit's portrait: select just that unit; the panel shows its stats.
		selection.click(e, false)
	else:
		selection.keep_type(e.type_id)


func _on_minimap_clicked(at: Vector3, button: int) -> void:
	if button == MOUSE_BUTTON_LEFT:
		if ability_input.is_active():
			g.game_orders._resolve_ability(_entity_at_world(Vector2(at.x, at.z), 1.5), at, Input.is_key_pressed(KEY_SHIFT))
		elif targeting.is_empty():
			camera_rig.focus(at)
		else:
			g.game_orders._resolve_target(_entity_at_world(Vector2(at.x, at.z), 1.5), at, Input.is_key_pressed(KEY_SHIFT))
	elif button == MOUSE_BUTTON_RIGHT:
		g.game_orders._smart_command(_entity_at_world(Vector2(at.x, at.z), 1.5), at, Input.is_key_pressed(KEY_SHIFT))
