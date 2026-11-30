## Neutral camps, third layer (extends neutral_creeps.gd): deaths, bounties,
## camp clearing, roaming, spawner waves, regrowing structures and alerts.
extends "neutral_creeps.gd"

## Deaths caused during this pass (death bursts, kamikazes) come after the
## ability pass already handled XP and hero deaths: finish them here.
func _late_deaths(from: int) -> void:
	var i := from
	while i < world.events.size():
		var ev: Dictionary = world.events[i]
		i += 1
		if ev["type"] != "died":
			continue
		var victim: Entity = world._by_id.get(ev["id"])
		var killer: Entity = world._by_id.get(ev["killer"])
		if victim != null:
			world.heroes.on_death(victim, killer.owner if killer != null else -1)
		if _creeps.has(ev["id"]):
			_on_creep_died(ev)
		elif _structs.has(ev["id"]):
			_on_structure_died(ev)
		elif int(ev["owner"]) == NEUTRAL and int(ev["kind"]) == Entity.Kind.UNIT:
			_on_neutral_unit_died(ev)


## This tick's deaths (bounty, drops, cleared camps) and hits on creeps (aggro).
func _scan_events() -> void:
	for ev: Dictionary in world.events.duplicate():
		match ev["type"]:
			"died":
				if _creeps.has(ev["id"]):
					_on_creep_died(ev)
				elif _structs.has(ev["id"]):
					_on_structure_died(ev)
				elif int(ev["owner"]) == NEUTRAL and int(ev["kind"]) == Entity.Kind.UNIT:
					_on_neutral_unit_died(ev)
			"damaged", "ability_damage":
				var camp_id := -1
				var c: Creep = _creeps.get(ev["id"])
				if c != null and c.state != State.RETURN:
					camp_id = c.camp_id
				elif c == null and _structs.has(ev["id"]):
					camp_id = (_structs[ev["id"]] as Structure).camp_id
				if camp_id < 0:
					continue
				var attacker: Entity = world.get_entity(ev.get("attacker", ev.get("source", -1)))
				if attacker != null and attacker.owner >= 0:
					_alert(_camps[camp_id], attacker, true)


func _on_creep_died(ev: Dictionary) -> void:
	var id: int = ev["id"]
	var c: Creep = _creeps[id]
	_creeps.erase(id)
	var camp: Camp = _camps[c.camp_id]
	camp.members.erase(id)
	var ud: GameData.UnitDef = world.data.units[ev["type_id"]]
	var killer: Entity = world._by_id.get(ev["killer"])
	var player: int = killer.owner if killer != null else NEUTRAL
	for sid in _structs:
		(_structs[sid] as Structure).spawned.erase(id)
	if not ud.death_ability.is_empty():
		_death_burst(world._by_id.get(id), ud.death_ability)
	if player >= 0 and not ud.creep_bounty.is_empty():
		world.add_resources(player, ud.creep_bounty)
		world._event("bounty", {"player": player, "victim": id, "type_id": ud.id, "amounts": ud.creep_bounty,
			"pos": ev["pos"]})
	# The kill's own loot rolls in sim/loot.gd (creep_<size> tables).
	_check_cleared(camp, player)


## Raiders, summons and hazards: bounty to the killer's owner (defending pays),
## death abilities go off. Hero XP for them comes from heroes.gd as for creeps.
func _on_neutral_unit_died(ev: Dictionary) -> void:
	var id: int = ev["id"]
	var ud: GameData.UnitDef = world.data.units[ev["type_id"]]
	for sid in _structs:
		(_structs[sid] as Structure).spawned.erase(id)
	if not ud.death_ability.is_empty():
		_death_burst(world._by_id.get(id), ud.death_ability)
	var killer: Entity = world._by_id.get(ev["killer"])
	var player: int = killer.owner if killer != null else NEUTRAL
	if player >= 0 and not ud.creep_bounty.is_empty():
		world.add_resources(player, ud.creep_bounty)
		world._event("bounty", {"player": player, "victim": id, "type_id": ud.id, "amounts": ud.creep_bounty, "pos": ev["pos"]})


## Roaming camps walk their patrol loop while calm, carrying their creeps'
## home spots along (so leash and return work wherever they are).
func _roam() -> void:
	for id in _camp_ids:
		var camp: Camp = _camps[id]
		if camp.patrol.is_empty() or camp.members.is_empty() or camp.target >= 0 or not _all_home(camp):
			continue
		var speed := 0
		for m in camp.members:
			var u: Entity = world.get_entity(m)
			if u != null and (speed == 0 or u.speed < speed):
				speed = u.speed
		# Wait for stragglers so the pack stays together.
		var lagging := false
		for m in camp.members:
			var u: Entity = world.get_entity(m)
			if u != null and Fixed.dist(u.position, (_creeps[m] as Creep).home) > Fixed.SCALE:
				lagging = true
		if lagging or speed <= 0:
			continue
		var goal: Vector2i = camp.patrol[camp.patrol_index]
		camp.center = Fixed.step_toward(camp.center, goal, speed)
		if camp.center == goal:
			camp.patrol_index = (camp.patrol_index + 1) % camp.patrol.size()
		for m in camp.members:
			var c: Creep = _creeps[m]
			c.home = camp.center + c.offset


func _check_cleared(camp: Camp, player: int) -> void:
	if camp.members.is_empty() and camp.structures.is_empty():
		camp.target = -1
		camp.respawn_left = camp.respawn_ticks
		world._event("camp_cleared", {"camp": camp.id, "player": player, "respawn_ticks": camp.respawn_ticks})
		# Camp loot (docs/LOOT.md): only when a player cleared it.
		if player >= 0:
			world.drop_loot("camp:%s" % camp.difficulty, camp.center, "camp")


## A dying creep's death ability goes off where it fell (the body is still
## indexed this tick, so it can be the effects' source).
func _death_burst(victim: Entity, ability_id: String) -> void:
	var a: GameData.AbilityDef = world.data.abilities.get(ability_id)
	if victim == null or a == null:
		return
	world._event("death_burst", {"id": victim.id, "ability": ability_id, "pos": victim.position, "radius": a.radius})
	world.abilities._apply_effects(victim, a, 1, null, victim.position, false)


func _on_structure_died(ev: Dictionary) -> void:
	var id: int = ev["id"]
	var s: Structure = _structs[id]
	_structs.erase(id)
	var bd: GameData.BuildingDef = world.data.buildings[ev["type_id"]]
	var killer: Entity = world._by_id.get(ev["killer"])
	var player: int = killer.owner if killer != null else NEUTRAL
	world._event("structure_destroyed", {"id": id, "type_id": bd.id, "player": player, "pos": ev["pos"],
		"opens_path": bd.blocks_pathing})
	if player >= 0:
		if not bd.dest_bounty.is_empty():
			world.add_resources(player, bd.dest_bounty)
			world._event("bounty", {"player": player, "victim": id, "type_id": bd.id, "amounts": bd.dest_bounty,
				"pos": ev["pos"]})
		if bd.dest_xp > 0:
			_share_xp(player, ev["pos"], bd.dest_xp)
	if not bd.dest_loot.is_empty() and player >= 0:
		world.drop_loot(bd.dest_loot, ev["pos"], bd.id)
	if s.camp_id >= 0:
		var camp: Camp = _camps[s.camp_id]
		camp.structures.erase(id)
		_check_cleared(camp, player)
	elif bd.dest_respawn_ticks > 0:
		_regrow.append({"type": bd.id, "pos": ev["pos"], "left": bd.dest_respawn_ticks})


## Structure XP: split evenly between the player's heroes in XP range.
func _share_xp(player: int, pos: Vector2i, amount: int) -> void:
	var takers: Array[Entity] = []
	for r in world.heroes.records:
		var h: Entity = world.get_entity(r.entity_id)
		if h != null and h.owner == player and not h.hidden \
				and Fixed.dist(h.position, pos) <= (world.data.heroes[h.type_id] as GameData.HeroDef).xp_radius:
			takers.append(h)
	takers.sort_custom(func(a: Entity, b: Entity) -> bool: return a.id < b.id)
	for h in takers:
		world.heroes.add_xp(h, amount / takers.size())


## Spawners send a wave every interval while below their cap. A calm camp's
## spawner only keeps one wave standing guard; waves up to max_alive come
## while the camp fights (keeps idle maps light: every unit costs per tick).
func _spawn_waves() -> void:
	var ids: Array = _structs.keys()
	ids.sort()
	for id: int in ids:
		var b: Entity = world.get_entity(id)
		var s: Structure = _structs[id]
		if b == null:
			continue
		var sp: Dictionary = (world.data.buildings[b.type_id] as GameData.BuildingDef).spawner
		if sp.is_empty():
			continue
		var cap := int(sp["max_alive"])
		if s.camp_id >= 0 and (_camps[s.camp_id] as Camp).target < 0:
			cap = mini(cap, int(sp["count"]))
		if s.spawned.size() >= cap:
			continue
		s.timer -= 1
		if s.timer > 0:
			continue
		s.timer = int(sp["interval_ticks"])
		var n := mini(int(sp["count"]), cap - s.spawned.size())
		var wave: Array[int] = []
		for k in n:
			var at := b.position + _ring(k + s.spawned.size(), b.radius + Fixed.SCALE)
			var e: Entity = world.spawn_unit(sp["unit"], NEUTRAL, at)
			s.spawned.append(e.id)
			wave.append(e.id)
			if s.camp_id >= 0:
				add_creep(e, s.camp_id, false)
				var camp: Camp = _camps[s.camp_id]
				if camp.target >= 0:
					var c: Creep = _creeps[e.id]
					c.state = State.FIGHT
					c.target = camp.target
		world._event("structure_spawned", {"id": id, "units": wave})


## Eight fixed directions around a point (integer, deterministic).
static func _ring(k: int, r: int) -> Vector2i:
	const DIRS := [Vector2i(1000, 0), Vector2i(0, 1000), Vector2i(-1000, 0), Vector2i(0, -1000),
		Vector2i(707, 707), Vector2i(-707, 707), Vector2i(-707, -707), Vector2i(707, -707)]
	var d: Vector2i = DIRS[k % 8]
	return Vector2i(d.x * r / 1000, d.y * r / 1000)


## Obstacles outside camps regrow after their respawn time, unless a unit is
## standing on the spot.
func _regrow_structures() -> void:
	var left: Array[Dictionary] = []
	for g: Dictionary in _regrow:
		g["left"] = int(g["left"]) - 1
		if int(g["left"]) > 0:
			left.append(g)
			continue
		var r: int = (world.data.buildings[g["type"]] as GameData.BuildingDef).radius
		var blocked := false
		for e: Entity in world.entities():
			if e.alive and e.is_unit() and Fixed.dist(e.position, g["pos"]) <= r + e.radius:
				blocked = true
				break
		if blocked:
			g["left"] = RESPAWN_RETRY_TICKS
			left.append(g)
			continue
		var b: Entity = world.spawn_building(g["type"], NEUTRAL, g["pos"])
		world._event("structure_regrown", {"id": b.id, "type_id": b.type_id, "pos": b.position})
	_regrow = left


## Alerts a camp (and the camps it calls) to `enemy`. Sleepers wake up.
func _alert(camp: Camp, enemy: Entity, call: bool) -> void:
	var was_calm := camp.target < 0
	camp.target = enemy.id
	for m in camp.members:
		var c: Creep = _creeps[m]
		if c.state == State.IDLE:
			c.state = State.FIGHT
			c.target = enemy.id
		var e: Entity = world.get_entity(m)
		if e != null and e.sleeping:
			e.sleeping = false
			world._event("creep_awake", {"id": e.id, "woken_by": enemy.id})
	if was_calm:
		world._event("camp_aggro", {"camp": camp.id, "target": enemy.id, "player": enemy.owner})
	if call:
		for other_id in camp.linked:
			var other: Camp = _camps[other_id]
			if other.target < 0 and not other.members.is_empty():
				_alert(other, enemy, false)


func _all_home(camp: Camp) -> bool:
	for m in camp.members:
		if (_creeps[m] as Creep).state != State.IDLE:
			return false
	return true
