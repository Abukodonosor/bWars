## Loot (docs/LOOT.md): kills, cleared camps and caches drop pickups on the
## ground; a player unit that walks over one (or is sent to it with a
## right-click) consumes it on the spot. No inventory, no slots: meat heals
## over time and feeds the colony, poison charges the next attacks with
## venom, essence gives hero XP (or evolution XP to other units), nectar
## mana, resin armor, spores speed, crystals minerals.
##
## Effects ride on the existing systems: buffs are the pickup's hidden
## ability applied through abilities._apply_effects (derived stats, stacking,
## anti-sustain healing), XP goes through heroes.add_xp.
##
## Pickups are not entities: no footprint for pathing, no collision, not
## selectable or targetable (like projectiles), with their own id sequence.
## Deterministic: drops roll on the world rng in event order, everything is
## iterated in id order and hashed. Queries never change state.
extends "loot/loot_base.gd"

## Command.pickup: the first unit that can use it walks over and consumes it.
func apply_command(cmd) -> void:
	var g := pickup(cmd.target_id)
	if g == null:
		world._reject(cmd, "nothing to pick up there")
		return
	var p := def(g.type)
	for u: Entity in world._commandable_units(cmd):
		if not _eligible(u, p):
			continue
		if _reaches(u, g, p):
			_consume(g, u)
			return
		var q := Entity.QueuedOrder.new()
		q.order = Entity.Order.MOVE
		q.target_pos = g.position
		u.queue.clear()
		world._start_order(u, q)
		_intents[u.id] = {"pickup": g.id, "pos": g.position}
		return
	world._reject(cmd, "heroes only" if p.heroes_only else "these units cannot use that")


# --- Per tick (after abilities.tick: this tick's deaths and hits are known) ---

func tick() -> void:
	_scan_events()
	_count_down()
	_collect()


## Deaths drop loot; hits by venom-charged attackers poison their target.
func _scan_events() -> void:
	for ev: Dictionary in world.events.duplicate():
		match ev["type"]:
			"died":
				_on_death(ev)
			"damaged":
				if not ev["splash"] and _venom.has(ev["attacker"]):
					_venom_hit(ev)


func _on_death(ev: Dictionary) -> void:
	var id: int = ev["id"]
	_intents.erase(id)
	_venom.erase(id)
	_evo_xp.erase(id)
	if ev["kind"] != Entity.Kind.UNIT:
		return
	var killer: Entity = world._by_id.get(ev["killer"])
	# Only kills by another player's units drop loot (no loot from own or
	# expired units, or from creeps killing players).
	if killer == null or killer.owner < 0 or world.allied(killer.owner, int(ev["owner"])):
		return
	var table := table_for_unit(ev["type_id"])
	if not table.is_empty():
		_roll(world.data.loot_tables[table], ev["pos"], ev["type_id"])


func _venom_hit(ev: Dictionary) -> void:
	var u: Entity = world.get_entity(ev["attacker"])
	var t: Entity = world.get_entity(ev["id"])
	if u == null or t == null or not t.is_unit():
		return
	var v: Dictionary = _venom[u.id]
	var p := def(v["type"])
	world.abilities._apply_effects(u, world.data.abilities[p.ability], 1, t, t.position, false)
	v["hits"] -= 1
	world._event("venom_hit", {"id": u.id, "target": t.id, "pickup_type": p.id, "hits": v["hits"]})
	if v["hits"] <= 0:
		_venom.erase(u.id)
		world._event("venom_ended", {"id": u.id, "pickup_type": p.id, "reason": "spent"})


func _count_down() -> void:
	var ids := _venom.keys()
	ids.sort()
	for id: int in ids:
		var v: Dictionary = _venom[id]
		v["ticks"] -= 1
		if v["ticks"] <= 0:
			_venom.erase(id)
			world._event("venom_ended", {"id": id, "pickup_type": v["type"], "reason": "expired"})
	var kept: Array[GroundPickup] = []
	for g in _ground:
		g.ticks_left -= 1
		if g.ticks_left > 0:
			kept.append(g)
		else:
			world._event("pickup_expired", {"pickup": g.id, "pickup_type": g.type, "pos": g.position})
	_ground = kept


## Every pickup goes to the unit sent for it, else the best eligible unit
## whose body is within its magnet radius: preferred units first (heroes
## below max level for essence, wounded units for meat), then the nearest,
## then the lowest id.
func _collect() -> void:
	var ids := _intents.keys()
	ids.sort()
	var sent := {}
	for id: int in ids:
		var u: Entity = world.get_entity(id)
		var it: Dictionary = _intents[id]
		var g := pickup(it["pickup"])
		if u == null or g == null:
			_intents.erase(id)
		elif _reaches(u, g, def(g.type)):
			if not sent.has(g.id):
				sent[g.id] = u
		elif u.order != Entity.Order.MOVE or u.target_pos != it["pos"]:
			# A new order replaced the walk.
			_intents.erase(id)
	for g in _ground.duplicate():
		var p := def(g.type)
		var u: Entity = sent.get(g.id)
		if u != null and _reaches(u, g, p) and _eligible(u, p):
			_intents.erase(u.id)
			world._clear_order(u)
			_consume(g, u)
			continue
		u = _best_picker(g, p)
		if u != null:
			_consume(g, u)


func _best_picker(g: GroundPickup, p: LootDefs.PickupDef) -> Entity:
	_near.clear()
	world.units_near(g.position, p.magnet, _near)
	var best: Entity = null
	var best_key := Vector3i.ZERO
	for u: Entity in _near:
		if not _eligible(u, p) or not _reaches(u, g, p):
			continue
		var key := Vector3i(0 if _preferred(u, p) else 1, Fixed.dist(u.position, g.position) - u.radius, u.id)
		if best == null or key < best_key:
			best = u
			best_key = key
	return best


func _preferred(u: Entity, p: LootDefs.PickupDef) -> bool:
	match p.kind:
		"xp":
			var r = world.heroes.record_of(u)
			return r != null and r.level < world.heroes.def_of(r).max_level
		"meat":
			return u.hp < world.max_hp(u)
	return false


func _reaches(u: Entity, g: GroundPickup, p: LootDefs.PickupDef) -> bool:
	return Fixed.dist(u.position, g.position) <= u.radius + p.magnet


func _consume(g: GroundPickup, u: Entity) -> void:
	var p := def(g.type)
	_ground.erase(g)
	match p.kind:
		"meat", "resin", "spore":
			world.abilities._apply_effects(u, world.data.abilities[p.ability], 1, u, u.position, false)
			if p.food > 0:
				world.add_resources(u.owner, {"food": p.food})
		"poison":
			_charge_venom(u, p)
		"xp":
			if world.heroes.is_hero(u):
				world.heroes.add_xp(u, p.amount_int)
			else:
				_evo_xp[u.id] = int(_evo_xp.get(u.id, 0)) + p.amount_int
				world._event("evolution_xp", {"id": u.id, "player": u.owner, "amount": p.amount_int,
					"total": _evo_xp[u.id]})
		"nectar":
			var s = world.abilities._state(u)
			s.mana_milli = mini(world.abilities.max_mana(u) * 1000, s.mana_milli + p.amount_int * 1000)
		"crystal":
			world.add_resources(u.owner, {"minerals": p.amount_int})
	world._event("pickup_consumed", {"pickup": g.id, "pickup_type": p.id, "kind": p.kind, "unit": u.id,
		"player": u.owner, "pos": g.position, "amount": p.amount_int})


## One venom charge per unit: the same poison adds hits (up to max_hits) and
## refreshes the time; a different one replaces it when at least as strong,
## otherwise only refreshes the time.
func _charge_venom(u: Entity, p: LootDefs.PickupDef) -> void:
	var v: Dictionary = _venom.get(u.id, {})
	if v.is_empty() or (v["type"] != p.id and p.amount_int >= def(v["type"]).amount_int):
		_venom[u.id] = {"type": p.id, "hits": p.hits, "ticks": p.duration_ticks}
	elif v["type"] == p.id:
		v["hits"] = mini(p.max_hits, int(v["hits"]) + p.hits)
		v["ticks"] = maxi(int(v["ticks"]), p.duration_ticks)
	else:
		v["ticks"] = maxi(int(v["ticks"]), p.duration_ticks)
	var now: Dictionary = _venom[u.id]
	world._event("venom_charged", {"id": u.id, "pickup_type": now["type"], "hits": now["hits"], "ticks": now["ticks"]})


func hash_into(h) -> void:
	h.add_int(_next_id)
	h.add_int(_ground.size())
	for g in _ground:
		g.hash_into(h)
	var ids := _intents.keys()
	ids.sort()
	for id: int in ids:
		h.add_int(id)
		h.add_int(_intents[id]["pickup"])
		h.add_vec(_intents[id]["pos"])
	ids = _venom.keys()
	ids.sort()
	for id: int in ids:
		h.add_int(id)
		h.add_str(_venom[id]["type"])
		h.add_int(_venom[id]["hits"])
		h.add_int(_venom[id]["ticks"])
	ids = _evo_xp.keys()
	ids.sort()
	for id: int in ids:
		h.add_int(id)
		h.add_int(_evo_xp[id])
