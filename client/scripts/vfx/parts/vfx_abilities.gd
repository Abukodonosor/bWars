## Spell effects for vfx_manager.gd: cast starts, casts, area centres,
## missiles and their flight.
extends RefCounted

const VfxManager = preload("res://scripts/vfx/vfx_manager.gd")
const GameData = preload("res://sim/game_data.gd")
const Fixed = preload("res://sim/fixed.gd")
const EntityViews = preload("res://scripts/entity_views.gd")
const VfxEffect = preload("res://scripts/vfx/vfx_effect.gd")

var vm: VfxManager


func _init(owner_: VfxManager) -> void:
	vm = owner_


func _on_cast_started(ev: Dictionary) -> void:
	var a := vm.vfx_helpers._def(ev["ability"])
	if a == null:
		return
	vm.cast_animation.emit(ev["id"], vm.table.cast_anim(a))
	if int(ev["ticks"]) <= 0:
		return
	_play_slot(a, "cast", {"anchor": ev["id"], "duration": ev["ticks"] * VfxManager.TICK_SECONDS + 0.15,
		"color": vm.table.ability_color(a), "key": "cast|%d" % ev["id"], "radius": vm.vfx_helpers._body_radius(ev["id"])})


func _on_ability_cast(ev: Dictionary) -> void:
	var a := vm.vfx_helpers._def(ev["ability"])
	if a == null:
		return
	var c := vm.table.ability_color(a)
	var caster: int = ev["id"]
	var cast_fx := vm.keyed("cast|%d" % caster)
	if cast_fx != null:
		cast_fx.release()
	_play_slot(a, "release", {"anchor": caster, "color": c})
	# Heal abilities also emit heal_spit / heal_pulse (sim/abilities.gd); those
	# events own the missile and pulse so a heal never shows twice.
	if vm._heal_sources.has(caster):
		return
	var flight := 0.0
	var missile := vm.table.ability_slot(a, "missile")
	var target: int = ev["target"]
	if not missile.is_empty():
		if target >= 0 and target != caster:
			flight = _missile(missile, caster, target, c, 0.0)
		elif a.needs_point():
			flight = _missile_to_point(missile, caster, EntityViews.to_3d(ev["pos"]), c)
	if target >= 0 and target != caster and not missile.is_empty():
		_play_slot(a, "hit", {"anchor": target, "color": c, "delay": flight})
	if int(ev["radius"]) > 0:
		var center: Variant = _area_center(a, ev, caster)
		if center == null:
			return
		var ctx := {"pos": center, "radius": Fixed.to_float(ev["radius"]),
			"color": c, "delay": flight}
		var area := vm.table.ability_slot(a, "area")
		if bool(vm.table.effect(area).get("zone", false)):
			ctx["duration"] = _ability_seconds(a, int(ev["level"]))
		_play_slot(a, "area", ctx)


## Where an ability's area lands, by the sim's rule (abilities.gd _targets):
## the cast point for point spells, else the target unit, else the caster.
## Self casts report pos (0, 0) in their events, so pos is not trusted there.
func _area_center(a: GameData.AbilityDef, ev: Dictionary, caster: int) -> Variant:
	if a.needs_point():
		return EntityViews.to_3d(ev["pos"])
	var target: int = ev.get("target", -1)
	if target >= 0 and target != caster:
		return vm.vfx_helpers._anchor_pos(target)
	return vm.vfx_helpers._anchor_pos(caster)


## Longest effect duration of the ability at `lvl`, for lingering zones.
func _ability_seconds(a: GameData.AbilityDef, lvl: int) -> float:
	var ticks := 0
	for f in a.effects:
		ticks = maxi(ticks, f.at(f.duration_ticks, f.duration_per_level_ticks, maxi(lvl, 1)))
	return ticks * VfxManager.TICK_SECONDS if ticks > 0 else float(vm.table.effect(vm.table.ability_slot(a, "area")).get("lifetime", 3.0))


func _play_slot(a: GameData.AbilityDef, slot: String, ctx: Dictionary) -> VfxEffect:
	var id := vm.table.ability_slot(a, slot)
	return vm.play(id, ctx) if not id.is_empty() else null


## Flies a missile effect from one entity to another; returns the flight time.
func _missile(effect_id: String, from_id: int, to_id: int, c: Color, delay: float) -> float:
	var a: Variant = vm.vfx_helpers._anchor_pos(from_id)
	var b: Variant = vm.vfx_helpers._anchor_pos(to_id)
	if a == null or b == null or effect_id.is_empty():
		return 0.0
	var from := (a as Vector3) + Vector3(0, VfxManager.LAUNCH_HEIGHT, 0)
	var to := (b as Vector3) + Vector3(0, VfxManager.LAUNCH_HEIGHT, 0)
	var flight := _flight(effect_id, from, to)
	vm.play(effect_id, {"pos": from, "from": from, "to": to, "flight": flight, "target_id": to_id,
		"color": c, "delay": delay})
	return flight


func _missile_to_point(effect_id: String, from_id: int, to: Vector3, c: Color) -> float:
	var a: Variant = vm.vfx_helpers._anchor_pos(from_id)
	if a == null:
		return 0.0
	var from := (a as Vector3) + Vector3(0, VfxManager.LAUNCH_HEIGHT, 0)
	var flight := _flight(effect_id, from, to)
	vm.play(effect_id, {"pos": from, "from": from, "to": to, "flight": flight, "color": c})
	return flight


func _flight(effect_id: String, from: Vector3, to: Vector3) -> float:
	var speed := float(vm.table.effect(effect_id).get("speed", VfxManager.DEFAULT_MISSILE_SPEED))
	return clampf(from.distance_to(to) / maxf(speed, 0.1), 0.12, 1.2)
