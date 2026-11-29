## Healing: heals with the anti-sustain rules, heal effects, heal zones and
## the recently-damaged and fatigue state (sim/abilities.gd).
extends RefCounted

const Abilities = preload("res://sim/abilities.gd")
const Fixed = preload("res://sim/fixed.gd")
const GameData = preload("res://sim/game_data.gd")
const Entity = preload("res://sim/entity.gd")

var ax: Abilities


func _init(owner_: Abilities) -> void:
	ax = owner_


## The one way HP is restored by abilities. Applies the anti-sustain rules
## (data/healing): fatigue from recent healing on this target, and a cut
## while it was damaged moments ago; never above max HP. Returns HP restored.
func heal(source: Entity, t: Entity, amount: int, ability_id: String) -> int:
	if amount <= 0 or t == null or not t.alive:
		return 0
	var rules: GameData.HealingRules = ax.world.data.healing
	var fatigue: int = ax._fatigue.get(t.id, 0)
	var eff := 100000 - mini(fatigue, rules.fatigue_max_pct * 1000)
	if ax._last_hit.has(t.id) and ax.world.tick - int(ax._last_hit[t.id]) <= rules.recent_damage_ticks:
		eff = eff * rules.recent_damage_pct / 100
	var applied := mini(amount * eff / 100000, ax.max_hp(t) - t.hp)
	if applied <= 0:
		return 0
	t.hp += applied
	ax._fatigue[t.id] = mini(fatigue + applied * rules.fatigue_per_100hp_milli / 100, rules.fatigue_max_pct * 1000)
	ax.world._event("healed", {"id": t.id, "amount": applied, "ability": ability_id,
		"source": source.id if source != null else -1})
	return applied


## Client VFX hooks: "heal_spit" for a single-target heal (a projectile of
## fluid / silk from source to target), "heal_pulse" for an area heal burst.
## amount is the planned healing (before the anti-sustain rules).
func _heal_vfx_event(u: Entity, a: GameData.AbilityDef, lvl: int, target: Entity, aim: Vector2i) -> void:
	var planned := 0
	var heals := false
	for f in a.effects:
		match f.type:
			"heal":
				heals = true
				planned += f.at(f.amount, f.amount_per_level, lvl)
			"hot":
				heals = true
				planned += f.at(f.dps_milli_per_tick, f.dps_per_level_milli_per_tick, lvl) \
					* f.at(f.duration_ticks, f.duration_per_level_ticks, lvl) / 1000
			"heal_zone":
				heals = true
	if not heals:
		return
	if a.needs_unit() and target != null:
		ax.world._event("heal_spit", {"source": u.id, "target": target.id, "amount": planned, "ability": a.id})
	else:
		ax.world._event("heal_pulse", {"source": u.id, "pos": aim if a.needs_point() else u.position,
			"radius": a.radius, "amount": planned, "ability": a.id})


## Zones pulse once a second on every ally inside (heal_pulse per pulse).
func _pulse_zones() -> void:
	var kept: Array[Dictionary] = []
	for z in ax.zones:
		z["ticks"] -= 1
		if z["ticks"] % Abilities.HEAL_PULSE_TICKS == 0:
			var src: Entity = ax.world.get_entity(z["source"])
			var healed := 0
			for t: Entity in ax.world.entities():
				if t.alive and t.is_unit() and ax.world.allied(t.owner, z["owner"]) and not t.hidden \
						and Fixed.dist(t.position, z["pos"]) <= z["radius"] + t.radius:
					healed += heal(src, t, z["per_pulse"], z["ability"])
			ax.world._event("heal_pulse", {"source": z["source"], "pos": z["pos"], "radius": z["radius"],
				"amount": healed, "ability": z["ability"]})
		if z["ticks"] > 0:
			kept.append(z)
	ax.zones = kept


## Marks units hit this tick (combat "damaged", spell damage) for the
## recently-damaged heal cut.
func _mark_damaged(limit: int) -> void:
	for i in limit:
		var ev: Dictionary = ax.world.events[i]
		if ev["type"] == "damaged" or ev["type"] == "ability_damage":
			if int(ev.get("amount", 0)) > 0:
				ax._last_hit[ev["id"]] = ax.world.tick


## Fatigue recovers over time; stale hit marks are dropped. Id order (keys
## are inserted in tick order, so sort for a stable walk).
func _decay_heal_state() -> void:
	var rules: GameData.HealingRules = ax.world.data.healing
	for id: int in ax._fatigue.keys():
		var v: int = ax._fatigue[id] - rules.fatigue_decay_milli_per_tick
		if v <= 0 or ax.world.get_entity(id) == null:
			ax._fatigue.erase(id)
		else:
			ax._fatigue[id] = v
	for id: int in ax._last_hit.keys():
		if ax.world.tick - int(ax._last_hit[id]) > rules.recent_damage_ticks:
			ax._last_hit.erase(id)
