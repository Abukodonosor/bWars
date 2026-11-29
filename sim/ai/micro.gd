## Unit micro for units in a fight, run every difficulty.micro_ticks:
##   - focus fire: targets scored by danger over time to kill (healers, siege
##     and the hero first, weak targets before healthy ones), shared out so the
##     group does not overkill one target while others hit freely;
##   - never cancels a windup (any new order refunds the attack, docs/COMBAT.md),
##     so re-targeting and kiting happen between shots: that is the stutter step;
##   - kiting: ranged units on cooldown step away from melee that can reach them;
##   - retreat: wounded units fall back to a healer (or the rally point) and
##     rejoin when healed;
##   - spreading against splash and catapults;
##   - healers stay behind the front and heal the most urgent ally;
##   - unit abilities (stuns on the most dangerous target, area spells on
##     clumps, charges at backliners, self spells when surrounded).
## The scoring functions are static so tests can check them in isolation.
extends "micro_casts.gd"

const MicroSurround = preload("micro_surround.gd")

## Ring play: surround isolated valuable targets, escape closing rings.
var _rings: MicroSurround = null

# --- The pass ---

func run() -> void:
	var w = bot.world
	var d: Dictionary = bot.difficulty
	var army = bot.army
	var members: Array[Entity] = army.fight_units()
	if members.is_empty():
		return
	var retreat_pct := int(d["retreat_hp_percent"])
	var micro_ticks := maxi(1, int(d["micro_ticks"]))
	# Own bodies by coarse cell, for local crowding (spread) and healer search.
	var healers: Array[Entity] = []
	var protect: Array[Entity] = []
	var group_dps := 0
	for u in members:
		var r := str(bot.snap.role.get(u.id, ""))
		if r == "healer":
			healers.append(u)
		if r == "healer" or r == "siege" or r == "hero":
			protect.append(u)
		group_dps += Metrics.dps_milli(bot.unit_def(u))
	if _rings == null:
		_rings = MicroSurround.new(bot)
	var ringed := _rings.run(members)
	var fighters: Array = []
	var candidates := {}
	var splash_near := false
	for u in members:
		if u.windup_timer > 0 or u.order == Entity.Order.CAST or ringed.has(u.id) \
				or u.order == Entity.Order.SURROUND or u.order == Entity.Order.HOLD_RING:
			continue
		var ud: GameData.UnitDef = bot.unit_def(u)
		var role := str(bot.snap.role.get(u.id, ""))
		_tmp.clear()
		bot.snap.hostiles_near(u.position, ud.acquire_range + ENGAGE_PAD, _tmp)
		var threat := _nearest_threat(u, _tmp)
		var hp_max: int = w.max_hp(u)
		# Retreating units: keep going, or rejoin.
		if army.is_retreating(u):
			if u.hp * 100 >= hp_max * REJOIN_HP_PCT or (threat == null and w.tick - army.retreat_tick(u) > REJOIN_TICKS):
				army.end_retreat(u)
			elif threat != null and u.order == Entity.Order.IDLE:
				bot.move([u], _retreat_point(u, healers))
			continue
		if role == "hero":
			continue  # HeroControl
		if _tmp.is_empty():
			continue
		if role == "worker" and not army.is_defender(u):
			continue
		if _rings.escape(u, members):
			continue
		if should_retreat(u.hp, hp_max, retreat_pct, threat != null and _threat_reaches(threat, u)):
			if bot.move([u], _retreat_point(u, healers)):
				army.start_retreat(u)
			continue
		if role == "healer":
			if bool(d["healer_micro"]):
				_healer(u, members, threat)
			continue
		for h: Entity in _tmp:
			if h.kind == Entity.Kind.UNIT:
				var hd: GameData.UnitDef = w.data.units[h.type_id]
				if hd.splash_radius > 0 or (hd.is_ranged() and not hd.projectile_homing):
					splash_near = true
		if bool(d["abilities"]) and u.ability_state != null and _cast_unit_abilities(u, _tmp):
			continue
		# Kite between shots.
		if bool(d["kiting"]) and ud.is_ranged() and threat != null:
			var td: GameData.UnitDef = w.data.units.get(threat.type_id)
			var reach := (td.attack_range if td != null else 0) + threat.radius + u.radius
			var gap := Fixed.dist(u.position, threat.position)
			var too_close := ud.attack_min_range > 0 and gap < ud.attack_min_range + u.radius + threat.radius
			if (too_close or should_kite(u.attack_cooldown, micro_ticks + 2, gap, reach)) \
					and (td == null or u.speed * 100 >= threat.speed * 85 or too_close):
				var p := _passable_away(u.position, threat.position)
				if p != u.position and bot.move([u], p):
					continue
		# Spread out against splash.
		if bool(d["spread"]) and splash_near and ud.is_ranged() and u.attack_cooldown > micro_ticks:
			var crowd := _crowd_center(u, members)
			if crowd != u.position:
				var p := _passable_away(u.position, crowd, 3 * Fixed.SCALE / 2)
				if p != u.position and bot.move([u], p):
					continue
		if not bool(d["focus_fire"]):
			continue
		var reach_u := ud.attack_range + u.radius
		fighters.append({"id": u.id, "pos": u.position, "reach": reach_u, "dps": Metrics.dps_milli(ud), "e": u})
		for h: Entity in _tmp:
			if not candidates.has(h.id) and w.can_attack(u, h):
				candidates[h.id] = h
	if fighters.is_empty() or candidates.is_empty():
		return
	var targets := _score_targets(candidates, group_dps, protect, members)
	var plan := assign_focus(fighters, targets)
	# Issue: one command per target with every unit switching to it.
	var by_target := {}
	for f: Dictionary in fighters:
		var u: Entity = f["e"]
		var tid := int(plan.get(u.id, -1))
		if tid < 0 or u.attack_target == tid:
			continue
		# Do not chase a new target away from a current one still in reach
		# unless the new one is clearly better.
		if u.attack_target >= 0 and w.get_entity(u.attack_target) != null and not _clearly_better(targets, tid, u.attack_target):
			continue
		var t: Entity = candidates[tid]
		if not w.can_attack(u, t):
			continue
		if not by_target.has(tid):
			by_target[tid] = []
		by_target[tid].append(u)
	var tids := by_target.keys()
	tids.sort()
	for tid: int in tids:
		if bot.budget() <= 0:
			return
		bot.attack(by_target[tid], candidates[tid])


func _clearly_better(targets: Array, new_id: int, old_id: int) -> bool:
	var s_new := 0
	var s_old := 0
	for t: Dictionary in targets:
		if t["id"] == new_id:
			s_new = t["score"]
		elif t["id"] == old_id:
			s_old = t["score"]
	return s_new > s_old * 13 / 10


func _score_targets(candidates: Dictionary, group_dps: int, protect: Array[Entity], members: Array[Entity]) -> Array:
	var w = bot.world
	var centre := Vector2i.ZERO
	for u in members:
		centre += u.position
	centre /= maxi(1, members.size())
	var out: Array = []
	var ids := candidates.keys()
	ids.sort()
	for id: int in ids:
		var e: Entity = candidates[id]
		var role := "building"
		var threat := 0
		var armor := 0
		if e.kind == Entity.Kind.UNIT:
			var ud: GameData.UnitDef = w.data.units[e.type_id]
			role = AiData.role_of(ud)
			threat = Metrics.dps_milli(ud)
			armor = ud.armor
		else:
			var bd: GameData.BuildingDef = w.data.buildings[e.type_id]
			armor = bd.armor
			if bd.weapon != null:
				role = "tower"
				threat = Metrics.dps_milli(bd.weapon)
		var near_ours := false
		for p in protect:
			if Fixed.dist(p.position, e.position) <= 4 * Fixed.SCALE:
				near_ours = true
				break
		var ehp := Metrics.ehp(e.hp, armor)
		var s := target_score(threat, role, ehp, group_dps, Fixed.dist(centre, e.position), near_ours,
			bot.army.harassing())
		out.append({"id": id, "pos": e.position, "score": s, "ehp": ehp})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["score"] > b["score"] or (a["score"] == b["score"] and a["id"] < b["id"]))
	if out.size() > MAX_TARGETS:
		out.resize(MAX_TARGETS)
	return out


## The nearest hostile unit in `list` that can attack `u`.
func _nearest_threat(u: Entity, list: Array) -> Entity:
	var best: Entity = null
	var best_d := 1 << 40
	for h: Entity in list:
		if h.kind != Entity.Kind.UNIT or not bot.world.can_attack(h, u):
			continue
		var dd := Fixed.dist(u.position, h.position)
		if dd < best_d:
			best_d = dd
			best = h
	return best


## A healer to run to (nearest within 25 units), else the rally point.
func _retreat_point(u: Entity, healers: Array[Entity]) -> Vector2i:
	var best: Entity = null
	var best_d := 25 * Fixed.SCALE
	for h in healers:
		if h == u:
			continue
		var dd := Fixed.dist(u.position, h.position)
		if dd < best_d:
			best_d = dd
			best = h
	if best != null:
		return best.position + bot.toward(best.position, bot.terrain.rally, Fixed.SCALE)
	return bot.terrain.rally


## A walkable point `step` away from `from` (tries the straight line, then
## turned 45 degrees either way).
func _passable_away(pos: Vector2i, from: Vector2i, step := KITE_STEP) -> Vector2i:
	var p := kite_point(pos, from, step)
	var w = bot.world
	if w.ground_passable(p):
		return bot.clamp_pos(p)
	var dir := p - pos
	for rot: Array in [[707, -707], [707, 707], [0, 1000], [0, -1000]]:
		var c := int(rot[0])
		var s := int(rot[1])
		var q := pos + Vector2i((dir.x * c - dir.y * s) / 1000, (dir.x * s + dir.y * c) / 1000)
		if w.ground_passable(q):
			return bot.clamp_pos(q)
	return pos


## Centre of own units crowding `u` (within 2 units), or u's own position.
func _crowd_center(u: Entity, members: Array[Entity]) -> Vector2i:
	var sum := Vector2i.ZERO
	var n := 0
	for m in members:
		if m != u and Fixed.dist(m.position, u.position) <= 2 * Fixed.SCALE:
			sum += m.position
			n += 1
	if n < 2:
		return u.position
	return sum / n
