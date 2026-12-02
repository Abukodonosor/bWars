## Shared lookups for the vfx parts: model calls, defs, anchor points,
## icon offsets, fog and distance culling, the effect pool.
extends RefCounted

const VfxManager = preload("res://scripts/vfx/vfx_manager.gd")
const GameData = preload("res://sim/game_data.gd")
const Fixed = preload("res://sim/fixed.gd")
const EntityViews = preload("res://scripts/entity_views.gd")
const VfxPool = preload("res://scripts/vfx/vfx_pool.gd")
const VfxEffect = preload("res://scripts/vfx/vfx_effect.gd")

var vm: VfxManager


func _init(owner_: VfxManager) -> void:
	vm = owner_


## Calls `method` on the entity's model if it implements it (see docs/VFX.md;
## play_cast(ability, phase) itself is driven by combat_fx.gd). Flyers are
## wrapped (ground root + lifted model), so look one level in.
func _model_call(id: int, method: String, kind: String) -> void:
	if vm.views == null:
		return
	var model: Node = vm.views.model_of(id)
	if model != null and not model.has_method(method) and model.get_child_count() > 0:
		model = model.get_child(0)
	if model == null or not model.has_method(method):
		return
	if method == "play_cast":
		model.call(method, kind)
	else:
		model.call(method)


func _def(ability_id: String) -> GameData.AbilityDef:
	if vm.world == null or ability_id.is_empty():
		return null
	return vm.world.data.abilities.get(ability_id)


func _anchor_pos(id: int) -> Variant:
	if id < 0:
		return null
	if vm.world != null and vm.world.get_entity(id) == null:
		return null
	if vm.views != null:
		var at: Variant = vm.views.interpolated_position(id)
		if at != null:
			return at
	var e := vm.world.get_entity(id) if vm.world != null else null
	if e == null:
		return null
	return EntityViews.to_3d(e.position)


func _icon_offset(id: int) -> Vector3:
	if vm.views != null:
		var top: Variant = vm.views.bar_anchor(id)
		var at: Variant = vm.views.interpolated_position(id)
		if top != null and at != null:
			return (top as Vector3) - (at as Vector3) + Vector3(0, 0.45, 0)
	return Vector3(0, VfxManager.ICON_HEIGHT, 0)


func _body_radius(id: int) -> float:
	var e := vm.world.get_entity(id) if vm.world != null else null
	return maxf(Fixed.to_float(e.radius), 0.35) if e != null else 0.5


## False when fog hides the effect's unit or point from the local player.
func _fog_allows(ctx: Dictionary) -> bool:
	var anchor := int(ctx.get("anchor", -1))
	if anchor >= 0:
		if not vm.shows.is_valid() or vm.world == null:
			return true
		var e := vm.world.get_entity(anchor)
		return e == null or bool(vm.shows.call(e))
	if not vm.point_shown.is_valid():
		return true
	var p: Vector3 = ctx["pos"]
	return bool(vm.point_shown.call(Vector2i(Fixed.from_float(p.x), Fixed.from_float(p.z))))


func _too_far(pos: Vector3, prio: int) -> bool:
	var cull := float(vm._tier_cfg.get("cull_distance", 0.0))
	if vm.camera == null or cull <= 0.0 or not vm.camera.is_inside_tree():
		return false
	return vm.camera.global_position.distance_to(pos) > cull * _reach(prio)


## Hero moments (priority 3) are visible a bit farther out.
static func _reach(prio: int) -> float:
	return 1.5 if prio >= 3 else 1.0


## The oldest running effect with the lowest priority not above `prio`.
func _cheapest(prio: int) -> VfxEffect:
	var best: VfxEffect = null
	for n in vm._active:
		if n.priority > prio:
			continue
		if best == null or n.priority < best.priority or (n.priority == best.priority and n.serial < best.serial):
			best = n
	return best


func _retire(n: VfxEffect) -> void:
	if vm._keyed.get(n.key) == n:
		vm._keyed.erase(n.key)
	n.stop()
	vm._active.erase(n)


func _pool(effect_id: String) -> VfxPool:
	var p: VfxPool = vm._pools.get(effect_id)
	if p == null:
		var script: GDScript = load(vm.table.script_path(effect_id))
		p = VfxPool.new(effect_id, vm.table.effect(effect_id), script, vm, vm._tier_cfg, vm.tier)
		vm._pools[effect_id] = p
	return p
