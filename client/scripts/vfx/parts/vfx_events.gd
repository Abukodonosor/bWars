## Sim events to effects for vfx_manager.gd: one dispatch per event type.
extends RefCounted

const VfxManager = preload("res://scripts/vfx/vfx_manager.gd")
const Fixed = preload("res://sim/fixed.gd")
const EntityViews = preload("res://scripts/entity_views.gd")

var vm: VfxManager


func _init(owner_: VfxManager) -> void:
	vm = owner_


## Call with world.events after each sim step.
func on_events(events: Array[Dictionary]) -> void:
	vm._steps += 1
	vm._heal_sources.clear()
	for ev in events:
		var t: String = ev["type"]
		if t == "heal_spit" or t == "heal_pulse":
			vm._heal_sources[ev["source"]] = true
	for ev in events:
		match ev["type"]:
			"cast_started":
				vm.vfx_abilities._on_cast_started(ev)
			"cast_cancelled", "channel_interrupted", "channel_finished":
				var c := vm.keyed("cast|%d" % ev["id"])
				if c != null:
					c.release()
				vm.vfx_helpers._model_call(ev["id"], "stop_cast", "")
			"ability_cast":
				vm.vfx_abilities._on_ability_cast(ev)
			"channel_tick":
				var a := vm.vfx_helpers._def(ev["ability"])
				var center: Variant = vm.vfx_abilities._area_center(a, ev, ev["id"]) if a != null else null
				if center != null:
					vm.vfx_abilities._play_slot(a, "channel", {"pos": center,
						"radius": Fixed.to_float(a.radius), "color": vm.table.ability_color(a)})
			"ability_damage":
				var a := vm.vfx_helpers._def(ev["ability"])
				if a != null and vm.table.ability_slot(a, "missile").is_empty():
					vm.vfx_abilities._play_slot(a, "hit", {"anchor": ev["id"], "color": vm.table.ability_color(a)})
			"buff_applied":
				vm.vfx_buffs._on_buff(ev)
			"buff_expired":
				vm.vfx_buffs._end_buff(ev)
			"healed":
				vm.vfx_buffs._on_healed(ev)
			"heal_spit":
				vm.vfx_abilities._missile(vm.vfx_combat._event_effect("heal_spit"), ev["source"], ev["target"], vm.vfx_buffs._heal_color(ev), 0.0)
			"heal_pulse", "heal_zone_started":
				var ent := vm.table.event_entry(ev["type"])
				var ctx := {"pos": EntityViews.to_3d(ev["pos"]), "radius": maxf(Fixed.to_float(ev["radius"]), 1.0),
					"color": vm.vfx_buffs._heal_color(ev)}
				if ev.has("ticks"):
					ctx["duration"] = ev["ticks"] * VfxManager.TICK_SECONDS
				vm.play(str(ent.get("effect", "")), ctx)
			"zone_ignited":
				# Burning zone (sim/ignition.gd): a flare, then fire for its burn time.
				var at := EntityViews.to_3d(ev["pos"])
				var r := maxf(Fixed.to_float(ev["radius"]), 1.0)
				vm.play("ember_burst", {"pos": at, "radius": r * 1.5, "color": vm.table.color("fire")})
				vm.play(str(vm.table.event_entry("zone_ignited").get("effect", "")), {"pos": at, "radius": r,
					"color": vm.table.color("fire"), "duration": ev["ticks"] * VfxManager.TICK_SECONDS})
			"zone_extinguished", "zone_burnt_out":
				vm.vfx_combat._play_event(ev["type"], {"pos": EntityViews.to_3d(ev["pos"])})
			"projectile_spawned":
				if vm.combat_projectiles:
					vm.vfx_combat._on_projectile_spawned(ev)
			"projectile_impact":
				if vm.combat_projectiles:
					vm.vfx_combat._on_projectile_impact(ev)
			"died":
				if vm.death_puffs:
					vm.vfx_combat._on_died(ev)
			"summoned", "hero_level_up", "hero_revived", "hero_transformed", "dashed", "knocked_back", "taunt_applied":
				vm.vfx_combat._play_event(ev["type"], {"anchor": ev["id"]})
			"burrowed", "unburrowed":
				var at: Variant = vm.vfx_helpers._anchor_pos(ev["id"])
				if at != null:
					vm.vfx_combat._play_event(ev["type"], {"pos": at})
			"attach_started", "attach_ended":
				# Parasite riders (sim/attach.gd): a blood puff on the host.
				vm.vfx_combat._play_event(ev["type"], {"anchor": ev["host"]})
			"plague_spread":
				vm.vfx_combat._play_event(ev["type"], {"anchor": ev["to"]})
			"egg_laid", "egg_hatched":
				vm.vfx_combat._play_event(ev["type"], {"pos": EntityViews.to_3d(ev["pos"])})
	vm.vfx_combat._update_trails()
	if vm._steps % VfxManager.AURA_SCAN_TICKS == 1:
		vm.vfx_buffs._scan_auras()
