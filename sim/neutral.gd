## Neutral creeps and mercenary camps (docs/NEUTRALS.md).
##
## Creep AI per camp member: IDLE at its home spot (asleep during its
## sleeps_at phase), FIGHT once the camp is aggroed, RETURN when it strays past
## the camp's leash radius or runs out of targets. Returning creeps ignore
## attacks, regenerate quickly and are fully healed at home. Aggro is per camp
## (group aggro, WC3 pulling): a player unit inside the guard radius, or any
## hit on a camp member, wakes and alerts every member, plus camps whose centres
## are within CALL_RADIUS.
##
## Deaths pay the creep's bounty to the killer's owner; loot comes from
## sim/loot.gd (creep_<size> tables on kills, camp:<difficulty> on a cleared
## camp, a structure's own loot table). Hero XP for creep kills stays in
## heroes.gd (the unit's level and xp fields).
##
## Neutral structures are buildings with a "destructible" block: obstacles
## (logs, boulders, webs) that block paths until destroyed and may regrow,
## caches that pay a big bounty, and spawners (nests, mounds, egg sacs) that
## feed their camp with waves until destroyed. Player units fight obstacles
## and caches only on an explicit order. Creeps may fire a death ability
## (puffball spore clouds); rooted creeps (speed 0, plants) only fight what
## they can reach.
##
## Mercenary camps are neutral buildings with a "mercenary" block: a player
## with a unit nearby hires from a limited, restocking stock (TRAIN command on
## the camp).
##
## Deterministic: camps, creeps, structures and stock are integer state iterated
## in id order and covered by hash_into().
extends "neutral/neutral_events.gd"

func tick() -> void:
	var first_new: int = world.events.size()
	_scan_events()
	_roam()
	_scan_camps()
	_spawn_waves()
	_respawns()
	_regrow_structures()
	_restock()
	raids.tick()
	_late_deaths(first_new)


## Calm, awake camps look for intruders inside their guard radius. A camp
## whose members have all gone home calms down.
func _scan_camps() -> void:
	var tick: int = world.tick
	for id in _camp_ids:
		var camp: Camp = _camps[id]
		if camp.members.is_empty():
			continue
		if camp.target >= 0:
			if _all_home(camp):
				camp.target = -1
			continue
		if (tick + id) % SCAN_TICKS != 0 or _all_asleep(camp):
			continue
		var enemy := _intruder(camp)
		if enemy != null:
			_alert(camp, enemy, true)


func _all_asleep(camp: Camp) -> bool:
	for m in camp.members:
		if not is_asleep(world.get_entity(m)):
			return false
	return true


## Nearest visible player unit inside the guard radius that some member can
## attack; ties go to the lower id.
func _intruder(camp: Camp) -> Entity:
	var best: Entity = null
	var best_d := 0
	var reach := camp.aggro
	if is_night():
		for m in camp.members:
			var u: Entity = world.get_entity(m)
			if u != null and (world.data.units[u.type_id] as GameData.UnitDef).sleeps_at == "day":
				reach = camp.aggro * NIGHT_AGGRO_PCT / 100
				break
	for e: Entity in world.entities():
		if not e.alive or e.kind != Entity.Kind.UNIT or e.owner < 0 or e.hidden or e.burrowed:
			continue
		var d := Fixed.dist(e.position, camp.center) - e.radius
		if d > reach or (best != null and d >= best_d):
			continue
		if camp.hunt and not _prey(e):
			continue
		for m in camp.members:
			if world.can_attack(world.get_entity(m), e):
				best = e
				best_d = d
				break
	return best


## Hunters want stragglers: a unit with no friend within LONE_RADIUS, or a
## worker away from its owner's buildings.
func _prey(e: Entity) -> bool:
	if (world.data.units[e.type_id] as GameData.UnitDef).has_tag(GameData.TAG_WORKER):
		var safe := false
		for b: Entity in world.entities():
			if b.alive and b.kind == Entity.Kind.BUILDING and b.owner == e.owner \
					and Fixed.dist(b.position, e.position) <= WORKER_SAFE_RADIUS + b.radius:
				safe = true
				break
		if not safe:
			return true
	for f: Entity in world.entities():
		if f != e and f.alive and f.kind == Entity.Kind.UNIT and f.owner == e.owner and Fixed.dist(f.position, e.position) <= LONE_RADIUS:
			return false
	return true


func _respawns() -> void:
	for id in _camp_ids:
		var camp: Camp = _camps[id]
		if camp.respawn_ticks <= 0 or not camp.members.is_empty() or not camp.structures.is_empty() or camp.respawn_left <= 0:
			continue
		camp.respawn_left -= 1
		if camp.respawn_left > 0:
			continue
		if _player_near(camp):
			camp.respawn_left = RESPAWN_RETRY_TICKS
			continue
		camp.center = camp.origin
		camp.patrol_index = 1 if not camp.patrol.is_empty() else 0
		for s: Dictionary in camp.spawns:
			if s.has("building"):
				add_structure(world.spawn_building(s["building"], NEUTRAL, s["pos"]), camp.id, false)
			else:
				add_creep(world.spawn_unit(s["unit"], NEUTRAL, s["pos"]), camp.id, false)
		world._event("camp_respawned", {"camp": camp.id, "units": camp.members.duplicate()})


func _player_near(camp: Camp) -> bool:
	for e: Entity in world.entities():
		if e.alive and e.kind == Entity.Kind.UNIT and e.owner >= 0 \
				and Fixed.dist(e.position, camp.center) <= camp.aggro + e.radius:
			return true
	return false


func _restock() -> void:
	for bid in _merc_ids:
		var b: Entity = world.get_entity(bid)
		if b == null:
			continue
		var offers: Array[Dictionary] = (world.data.buildings[b.type_id] as GameData.BuildingDef).merc_offers
		var slots: Array = _merc[bid]
		for i in offers.size():
			var s: Dictionary = slots[i]
			if int(s["stock"]) >= int(offers[i]["stock"]) or int(s["timer"]) <= 0:
				continue
			s["timer"] = int(s["timer"]) - 1
			if int(s["timer"]) == 0:
				s["stock"] = int(s["stock"]) + 1
				if int(s["stock"]) < int(offers[i]["stock"]):
					s["timer"] = int(offers[i]["restock_ticks"])
				world._event("merc_restocked", {"building": bid, "unit": offers[i]["unit"], "stock": s["stock"]})


func hash_into(h) -> void:
	h.add_int(_camp_ids.size())
	for id in _camp_ids:
		(_camps[id] as Camp).hash_into(h)
	var ids: Array = _creeps.keys()
	ids.sort()
	h.add_int(ids.size())
	for id: int in ids:
		h.add_int(id)
		(_creeps[id] as Creep).hash_into(h)
	var sids: Array = _structs.keys()
	sids.sort()
	h.add_int(sids.size())
	for id: int in sids:
		h.add_int(id)
		(_structs[id] as Structure).hash_into(h)
	raids.hash_into(h)
	h.add_int(_regrow.size())
	for g: Dictionary in _regrow:
		h.add_str(g["type"])
		h.add_vec(g["pos"])
		h.add_int(g["left"])
	for bid in _merc_ids:
		h.add_int(bid)
		for s: Dictionary in _merc[bid]:
			h.add_int(s["stock"])
			h.add_int(s["timer"])
