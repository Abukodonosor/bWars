## Combat projectiles, impacts, trails and death effects for vfx_manager.gd.
extends RefCounted

const VfxManager = preload("res://scripts/vfx/vfx_manager.gd")
const Entity = preload("res://sim/entity.gd")
const GameData = preload("res://sim/game_data.gd")
const Fixed = preload("res://sim/fixed.gd")
const EntityViews = preload("res://scripts/entity_views.gd")
const VfxEffect = preload("res://scripts/vfx/vfx_effect.gd")

var vm: VfxManager


func _init(owner_: VfxManager) -> void:
	vm = owner_


func _on_projectile_spawned(ev: Dictionary) -> void:
	var style := vm.table.projectile_style(str(ev.get("attacker_type", "")), str(ev.get("damage_type", "")))
	var h := VfxManager.AIR_HEIGHT if bool(ev.get("target_air", false)) else VfxManager.LAUNCH_HEIGHT
	var from := EntityViews.to_3d(ev["pos"]) + Vector3(0, VfxManager.LAUNCH_HEIGHT, 0)
	var fx := vm.play(str(style.get("trail", "")), {"pos": from, "from": from, "height": h,
		"color": vm.table.color(str(style.get("color", "arcane")))})
	vm._trails[ev["projectile"]] = {"fx": fx, "style": style, "serial": fx.serial if fx != null else -1, "height": h}


func _on_projectile_impact(ev: Dictionary) -> void:
	var rec: Dictionary = vm._trails.get(ev["projectile"], {})
	vm._trails.erase(ev["projectile"])
	var h: float = rec.get("height", VfxManager.LAUNCH_HEIGHT)
	var at := EntityViews.to_3d(ev["pos"]) + Vector3(0, h, 0)
	var fx: VfxEffect = rec.get("fx")
	if fx != null and fx.active and fx.serial == int(rec["serial"]) and fx.has_method("land"):
		fx.call("land", at)
	if bool(ev.get("expired", false)):
		_play_event("projectile_fizzle", {"pos": at})
		return
	var style: Dictionary = rec.get("style", vm.table.projectile_style("", ""))
	vm.play(str(style.get("impact", "")), {"pos": at, "radius": 0.6,
		"color": vm.table.color(str(style.get("color", "arcane")))})


## Moves every tracked trail head to its projectile's new sim position.
func _update_trails() -> void:
	if vm.world == null or vm._trails.is_empty():
		return
	for p in vm.world.projectiles():
		var rec: Dictionary = vm._trails.get(p.id, {})
		if rec.is_empty():
			continue
		var fx: VfxEffect = rec["fx"]
		if fx != null and fx.active and fx.serial == int(rec["serial"]) and fx.has_method("push"):
			fx.call("push", EntityViews.to_3d(p.position) + Vector3(0, float(rec["height"]), 0), VfxManager.TICK_SECONDS)


func _on_died(ev: Dictionary) -> void:
	var at: Variant = vm.views.interpolated_position(ev["id"]) if vm.views != null else null
	var pos: Vector3 = at if at != null else EntityViews.to_3d(ev["pos"])
	if int(ev["kind"]) == Entity.Kind.BUILDING:
		_play_event("died_building", {"pos": pos})
		return
	if int(ev["kind"]) != Entity.Kind.UNIT:
		return
	var r := 0.5
	if vm.world != null and vm.world.data.units.has(ev["type_id"]):
		r = Fixed.to_float((vm.world.data.units[ev["type_id"]] as GameData.UnitDef).radius)
	vm.play(str(vm.table.event_entry("died").get("effect", "")), {"pos": pos, "radius": maxf(r, 0.3),
		"color": vm.table.ichor_color(str(ev["type_id"]))})


func _play_event(type: String, ctx: Dictionary) -> VfxEffect:
	var ent := vm.table.event_entry(type)
	if ent.is_empty():
		return null
	if not ctx.has("color"):
		ctx["color"] = vm.table.color(str(ent.get("color", "arcane")))
	if ent.has("radius"):
		ctx["radius"] = float(ent["radius"])
	elif ctx.has("anchor") and not ctx.has("radius"):
		ctx["radius"] = vm.vfx_helpers._body_radius(int(ctx["anchor"]))
	return vm.play(str(ent.get("effect", "")), ctx)


func _event_effect(type: String) -> String:
	return str(vm.table.event_entry(type).get("effect", ""))
