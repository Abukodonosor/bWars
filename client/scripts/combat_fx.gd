## Cosmetic combat from sim state and events: attack wind-ups and strikes on
## the models, projectiles with trails, impact splashes, hit sparks and ichor
## puffs, hit reactions and deaths. Purely visual; never touches the sim.
##
## Two event dialects are understood:
##  * combat with windups/projectiles (attack_windup, attack_hit,
##    attack_cancelled, projectile_spawned, projectile_impact, damaged, died)
##  * the older instant combat ("attacked" with a ranged flag, "died"); the
##    wind-up is then inferred from the attacker's cooldown and the projectile
##    is flown client-side.
## Every effect is also callable by entity id (play_*), so new sim events can
## be wired to them without touching the animation code.
extends "res://scripts/combat_fx/fx_play.gd"


# --- events ---

## Call with world.events after each sim step.
func on_events(events: Array[Dictionary]) -> void:
	PerfStats.sim_end()   # game.gd calls this right after world.step()
	for ev in events:
		match str(ev["type"]):
			"attack_windup":
				_sim_windups = true
				var ticks := int(ev.get("windup_ticks", 0))
				play_windup(int(ev["attacker"]), str(ev.get("kind", "")), float(ticks) / Fixed.TICK_RATE)
			"attack_cancelled":
				cancel_windup(int(ev["attacker"]))
			"attack_hit":
				play_strike(int(ev["attacker"]), int(ev["target"]), "melee")
				if bool(ev.get("hit", true)):
					play_hit(int(ev["target"]), int(ev["attacker"]), 1.0, "melee")
			"projectile_spawned":
				_sim_projectiles = true
				var a := int(ev["attacker"])
				play_strike(a, int(ev.get("target", -1)), "ranged")
				var aim: Variant = null
				if ev.has("aim"):
					aim = EntityViews.to_3d(ev["aim"])
				var spd := Fixed.to_float(int(ev.get("speed", 0))) * Fixed.TICK_RATE
				var node := spawn_projectile(a, int(ev.get("target", -1)), _style_of(str(ev.get("attacker_type", "")),
						str(ev.get("damage_type", ""))), aim, spd if spd > 0.0 else FALLBACK_PROJECTILE_SPEED,
						bool(ev.get("homing", false)))
				if node != null:
					_projectiles[int(ev["projectile"])] = node
			"projectile_impact":
				var node: Node = _projectiles.get(int(ev["projectile"]))
				_projectiles.erase(int(ev["projectile"]))
				var at := EntityViews.to_3d(ev["pos"]) if ev.has("pos") else Vector3.ZERO
				if node != null and is_instance_valid(node):
					(node as Projectile).land(at + Vector3(0, 0.5, 0), not bool(ev.get("expired", false)))
				if bool(ev.get("hit", false)):
					play_hit(int(ev.get("target", -1)), int(ev.get("attacker", -1)), 0.8, "ranged")
			"damaged":
				# Splash victims (and anything not already reacting to a hit).
				if bool(ev.get("splash", false)):
					play_hit(int(ev["id"]), int(ev.get("attacker", -1)), 0.6, "splash")
			"attacked":
				if _sim_windups:
					continue   # covered by attack_hit / projectile_spawned
				var a := int(ev["attacker"])
				var t := int(ev["target"])
				var ranged := bool(ev.get("ranged", false))
				play_strike(a, t, "ranged" if ranged else "melee")
				if ranged:
					var node := spawn_projectile(a, t, _style_of(_type_of(a), ""))
					if node != null:
						node.landed.connect(func(_at: Vector3, _st: String) -> void: play_hit(t, a, 0.8, "ranged"),
								CONNECT_ONE_SHOT)
				else:
					play_hit(t, a, 1.0, "melee")
			"cast_started":
				var caster := _rig(int(ev.get("id", -1)))
				if caster != null and caster.has_method("play_cast"):
					caster.call("play_cast", str(ev.get("ability", "")), "start")
			"ability_cast":
				if str(ev.get("ability", "")).contains("volley"):
					var tp: Variant = ev.get("target_pos")
					if tp is Vector2i:
						spawn_volley(int(ev.get("id", -1)), EntityViews.to_3d(tp), 10, 1.8)
				var caster := _rig(int(ev.get("id", -1)))
				if caster != null and caster.has_method("play_cast"):
					caster.call("play_cast", str(ev.get("ability", "")), "cast")
			"deposited":
				play_deposit(int(ev["id"]), int(ev.get("amount", 0)), str(ev.get("resource", "")))
			"construction_progress":
				play_build_dust(int(ev["id"]))
			"mutated":
				views.mark_mutation(int(ev["from_id"]), int(ev["to_id"]))
				play_mutation_exit(int(ev["to_id"]))
			"died":
				var id := int(ev["id"])
				cancel_windup(id)
				views.mark_dying(id)
				if int(ev.get("kind", Entity.Kind.UNIT)) == Entity.Kind.UNIT:
					play_death_splash(id)


func _process(delta: float) -> void:
	if world == null or views == null:
		return
	_shake_tick(delta)
	for id: int in _windups.keys():
		var w: Dictionary = _windups[id]
		w.t += delta
		var rig := _rig(id)
		if rig == null:
			_windups.erase(id)
			continue
		rig.call("set_windup", clampf(w.t / maxf(w.dur, 0.05), 0.0, 1.0), w.kind, w.dur)
	if not _sim_windups:
		_infer_windups()


## Old dialect: a unit in range with its cooldown nearly done is winding up.
func _infer_windups() -> void:
	var windup_ticks := INFERRED_WINDUP_S * Fixed.TICK_RATE
	for e in world.entities():
		if not e.is_unit() or e.attack_target < 0:
			continue
		var rig := _rig(e.id)
		if rig == null:
			continue
		var amount := 0.0
		var t := world.get_entity(e.attack_target)
		var ud = world.data.units.get(e.type_id)
		if t != null and ud != null and ud.attack_damage > 0 and e.attack_cooldown > 0:
			var span := minf(windup_ticks, ud.attack_cooldown_ticks * 0.6)
			var in_range: bool = Fixed.dist(e.position, t.position) <= ud.attack_range + e.radius + t.radius + 200
			if in_range and e.attack_cooldown <= span:
				amount = 1.0 - e.attack_cooldown / maxf(span, 1.0)
		rig.call("set_windup", amount, _kind_of(e.type_id))

