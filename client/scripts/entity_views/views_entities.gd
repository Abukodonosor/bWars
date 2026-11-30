## Per-entity work/build sync, facing, creation and removal for entity_views.gd.
extends "res://scripts/entity_views/views_base.gd"


## Work gestures and cargo from the worker's sim state (only on change):
## harvesting at a node -> gather_minerals / gather_food, standing in a
## build slot at a site under construction -> build; carry -> set_cargo.
func _sync_work(e: Entity, v: Dictionary) -> void:
	var rig: Node3D = v.get("rig")
	if rig == null or not rig.has_method("play_work"):
		return
	var kind := ""
	if e.order == Entity.Order.GATHER and e.gather_phase == Entity.GatherPhase.HARVEST:
		var node := world.get_entity(e.target_id)
		kind = "gather_minerals" if node != null and node.resource_kind == "minerals" else "gather_food"
	elif e.order == Entity.Order.BUILD and int(e.get("build_slot")) >= 0:
		var site := world.get_entity(e.target_id)
		if site != null and site.constructing:
			kind = "build"
	if v.get("work", "") != kind:
		v["work"] = kind
		rig.call("play_work", kind)
	var cargo_key := "%s:%d" % [e.carry_resource, e.carry_amount]
	if v.get("cargo", "") != cargo_key:
		v["cargo"] = cargo_key
		rig.call("set_cargo", e.carry_resource, e.carry_amount)


## Construction stage and damage state from the sim. Models without the
## stage API just rise out of the ground.
func _sync_building(e: Entity, model: Node3D) -> void:
	var p := 1.0 if not e.constructing else float(e.build_progress) / maxi(e.build_total, 1)
	if not model.has_method("set_construction"):
		model.scale = Vector3(1.0, 0.2 + 0.8 * p, 1.0)
		return
	model.call("set_construction", p)
	if model.has_method("set_working"):
		var busy: bool = not e.production.is_empty()
		if not busy and world.has_method("mutations_in"):
			busy = not world.mutations_in(e.id).is_empty()
		model.call("set_working", busy)
	var bd = world.data.buildings.get(e.type_id)
	if bd != null and bd.hp > 0 and not e.constructing:
		model.call("set_damage", 1.0 - clampf(float(e.hp) / bd.hp, 0.0, 1.0))


## Facing from sim state: the sim's own facing when it exposes one, else the
## movement direction of the last tick, else toward the attack target. The
## model turns toward it at a capped rate, so path corners and retargets
## read as turns, not pops.
func _turn(e: Entity, v: Dictionary, root: Node3D, from: Vector3, target: Vector3, dt: float) -> void:
	var want: Variant = desired_yaw(e, from, target, root.position)
	var yaw: float = v.get("yaw", root.rotation.y)
	if want != null:
		if dt <= 0.0:
			yaw = want
		else:
			var diff := wrapf(float(want) - yaw, -PI, PI)
			var step := diff * (1.0 - exp(-TURN_EASE * dt))
			yaw += clampf(step, -TURN_RATE * dt, TURN_RATE * dt)
	v["yaw"] = yaw
	root.rotation.y = yaw


## The yaw a unit should face (models face -Z), or null to hold the last one:
## 1. moving: the direction it actually moves on screen (this tick's step),
##    so the body always walks head first, never crabwise. The sim's
##    collision pass and terrain push-out move units without touching
##    `velocity`, so in a crowd velocity can point 90 degrees off the real
##    motion (the user's askew screenshot); velocity is only the fallback
##    when the step is too small to trust;
## 2. attacking or casting: toward the target;
## 3. otherwise the sim's facing (it keeps turning a standing unit).
func desired_yaw(e: Entity, from: Vector3, target: Vector3, at: Vector3) -> Variant:
	var step := Vector2(target.x - from.x, target.z - from.z)
	var vel: Variant = e.get("velocity")
	var moving: bool = vel is Vector2i and (vel as Vector2i) != Vector2i.ZERO
	var vel_len := Vector2(vel).length() / Fixed.SCALE if moving else 0.0
	# A real walk step: a good fraction of the sim's speed, or clearly moving
	# while velocity is zero (pushed along a wall, tunnel exit, knockback).
	if step.length() >= maxf(vel_len * STEP_TRUST, MIN_STEP):
		return dir_to_yaw(step)
	if moving:
		return dir_to_yaw(Vector2(vel))
	var tid := e.attack_target if e.attack_target >= 0 else (e.target_id if e.order == Entity.Order.CAST else -1)
	var t: Entity = world.get_entity(tid) if tid >= 0 else null
	if t != null:
		var tp := to_3d(t.position)
		if Vector2(tp.x - at.x, tp.z - at.z).length_squared() > 0.0001:
			return dir_to_yaw(Vector2(tp.x - at.x, tp.z - at.z))
	elif e.order == Entity.Order.CAST and e.target_id < 0:
		var gp := to_3d(e.target_pos)
		if Vector2(gp.x - at.x, gp.z - at.z).length_squared() > 0.0001:
			return dir_to_yaw(Vector2(gp.x - at.x, gp.z - at.z))
	return sim_facing(e)


## Model yaw (rotation.y) that points a -Z-forward model along the sim
## direction `d` (sim x -> 3D x, sim y -> 3D z).
static func dir_to_yaw(d: Vector2) -> float:
	return atan2(-d.x, -d.y)


## The sim's facing for `e` as a model yaw, or null when the sim has none.
## The sim stores facing in 1/Fixed.ANGLE_FULL turns, 0 = +x, a quarter turn
## = +y (client +z). (A float facing is read as radians, a vector as a
## direction.)
static func sim_facing(e: Entity) -> Variant:
	var f: Variant = e.get("facing")
	var dir := Vector2.ZERO
	if f is float:
		dir = Vector2(cos(f), sin(f))
	elif f is int:
		var a: float = Fixed.angle_to_radians(f)
		dir = Vector2(cos(a), sin(a))
	elif f is Vector2 or f is Vector2i:
		dir = Vector2(f)
	if dir.length_squared() < 1e-6:
		return null
	return dir_to_yaw(dir)


## Marks a mutation this step (call before the next sync()): from_id's model
## fades out, to_id's grows in.
func mark_mutation(from_id: int, to_id: int) -> void:
	_mutating[from_id] = to_id
	_grow_in[to_id] = true


## Marks an entity as killed this step (call before the next sync()).
func mark_dying(id: int) -> void:
	_dying[id] = true


func _remove(id: int) -> void:
	var v: Dictionary = _views[id]
	_views.erase(id)
	var root: Node3D = v["root"]
	if _mutating.has(id):
		_mutating.erase(id)
		root.name = "Mutating_%d" % id
		TransformFx.fade_out(root)
		return
	if not _dying.has(id):
		root.queue_free()
		return
	_dying.erase(id)
	var rig := animated_model(v["model"])
	if rig == null or not rig.has_method("die"):
		root.queue_free()
		return
	# The corpse stays in the world until its death animation is over.
	var t: float = rig.call("die")
	root.name = "Corpse_%d" % id
	get_tree().create_timer(t).timeout.connect(root.queue_free)


## The node with the animation API (strike/hit/die): flyers are wrapped in a
## ground root with the model one level in.
static func animated_model(model: Node) -> Node:
	if model == null:
		return null
	if model.has_method("die") or model.has_method("strike"):
		return model
	for c in model.get_children():
		if c.has_method("die") or c.has_method("strike"):
			return c
	return model


## Nodes shrink as they are mined; when low, a crystal dims and a food
## source wilts (droops and flattens), so a glance tells which to replace.
func _show_depletion(e: Entity, v: Dictionary) -> void:
	var frac := clampf(float(e.resource_amount) / maxi(maxi(e.resource_max, e.resource_amount), 1), 0.0, 1.0)
	var s := 0.45 + 0.55 * frac
	var model: Node3D = v["model"]
	var low := frac <= 0.25
	if e.resource_kind == "food" and low:
		model.scale = Vector3(s * 1.1, s * 0.6, s * 1.1)
		model.rotation.x = 0.25
	else:
		model.scale = Vector3(s, s, s)
		model.rotation.x = 0.0
	if v.get("low", false) != low:
		v["low"] = low
		for g in model.find_children("*", "GeometryInstance3D", true, false):
			(g as GeometryInstance3D).transparency = 0.35 if low and e.resource_kind != "food" else 0.0


## World-space point above the entity for health bars, or null if unknown.
func bar_anchor(id: int) -> Variant:
	var v: Dictionary = _views.get(id, {})
	if v.is_empty() or _fogged.has(id):
		return null
	return (v["root"] as Node3D).position + Vector3(0, v["height"] + 0.35, 0)


func model_of(id: int) -> Node3D:
	var v: Dictionary = _views.get(id, {})
	return v.get("model") if not v.is_empty() else null


## Null for entities hidden by fog, so picking and overlays skip them.
func interpolated_position(id: int) -> Variant:
	var v: Dictionary = _views.get(id, {})
	return (v["root"] as Node3D).position if not v.is_empty() and not _fogged.has(id) else null


## Hidden by fog of war this frame.
func is_fogged(id: int) -> bool:
	return _fogged.has(id)


func _create(e: Entity) -> Dictionary:
	var root := Node3D.new()
	root.name = "E%d_%s" % [e.id, e.type_id]
	var radius := Fixed.to_float(e.radius)
	var category := ModelFactory.Category.RESOURCE
	var worker := false
	var hover := 0.0
	match e.kind:
		Entity.Kind.UNIT:
			category = ModelFactory.Category.UNIT
			var ud: GameData.UnitDef = world.data.units[e.type_id]
			worker = ud.has_tag(GameData.TAG_WORKER)
			# Flyers and hover units (low flyers on the ground layer) are lifted.
			if ud.flight_height > 0:
				hover = Fixed.to_float(ud.flight_height)
		Entity.Kind.BUILDING:
			category = ModelFactory.Category.BUILDING
	var model := ModelFactory.create(e.type_id, category, player_color(e.owner), radius, worker, hover, species_of(e.owner))
	root.add_child(model)
	add_child(root)
	var anim := animated_model(model)
	var rig: Node3D = anim if anim != null and anim.has_method("set_lod") else null
	return {"root": root, "model": model, "height": ModelFactory.model_height(model), "radius": radius,
		"ring_color": _ring_color(e), "rig": rig, "air": hover > 0.0, "type": e.type_id}


## The entity changed type in place (a hero evolving to its hybrid/apex
## form): build the new model and play the transformation.
func _swap_model(e: Entity, v: Dictionary) -> void:
	var old: Node3D = v["model"]
	var fresh := _create(e)
	var new_root: Node3D = fresh["root"]
	var new_model: Node3D = fresh["model"]
	new_root.remove_child(new_model)
	new_root.queue_free()
	(v["root"] as Node3D).add_child(new_model)
	v["model"] = new_model
	v["rig"] = fresh["rig"]
	v["height"] = fresh["height"]
	v["radius"] = fresh["radius"]
	v["type"] = e.type_id
	old.name = "Evolving"
	TransformFx.play(old, new_model)


## The owner's species ("" = base faction), from the game's per-player
## species picks (game.gd `species`); red ants build in scorched clay.
func species_of(owner_id: int) -> String:
	var sp: Variant = get_parent().get("species") if get_parent() != null else null
	if sp is Array and owner_id >= 0 and owner_id < (sp as Array).size():
		return str(sp[owner_id])
	return ""


func _ring_color(e: Entity) -> Color:
	return Relation.ring(world, local_player, e.owner)
