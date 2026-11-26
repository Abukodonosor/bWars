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
extends RefCounted

const Fixed = preload("../fixed.gd")
const GameData = preload("../game_data.gd")
const Entity = preload("../entity.gd")
const Metrics = preload("metrics.gd")
const AiData = preload("ai_data.gd")

## Seconds a group should need to kill a target before more units join it.
const KILL_WINDOW_DS := 20
## Units fight what is within their sight plus this (fixed-point).
const ENGAGE_PAD := 3 * Fixed.SCALE
## Top targets considered per pass.
const MAX_TARGETS := 10
## Kiting: step length, and the gap kept beyond the chaser's reach.
const KITE_STEP := 2 * Fixed.SCALE
const KITE_MARGIN := 3 * Fixed.SCALE / 2
## Wounded units rejoin at this HP percent (or after REJOIN_TICKS out of danger).
const REJOIN_HP_PCT := 70
const REJOIN_TICKS := 8 * Fixed.TICK_RATE
## Target score multipliers by role (percent).
const ROLE_MULT := {"healer": 260, "siege": 200, "hero": 220, "ranged": 140, "trap": 150, "support": 150,
	"anti_air": 130, "kamikaze": 170, "melee": 100, "worker": 45, "summon": 60, "building": 12, "tower": 160}

var _bot_ref: WeakRef
var bot:
	get:
		return _bot_ref.get_ref()
## Ability id -> class (see classify), cached.
var _ability_class: Dictionary = {}
var _tmp: Array = []


func _init(b) -> void:
	_bot_ref = weakref(b)


# --- Pure scoring (tested in sim/tests/test_bot_micro.gd) ---

## How much a target is worth hitting now. Higher = sooner.
## `threat_milli` is its DPS x1000, `ehp_now` its effective HP left,
## `group_dps_milli` what our nearby units deal, `dist` fixed-point from us.
static func target_score(threat_milli: int, role: String, ehp_now: int, group_dps_milli: int, dist: int,
		near_ours := false, harassing := false) -> int:
	var base := maxi(threat_milli, 4000)
	var mult: int = ROLE_MULT.get(role, 100)
	if harassing and role == "worker":
		mult = 400
	# Time to kill in deciseconds with the group's damage.
	var ttk_ds := ehp_now * 10000 / maxi(1, group_dps_milli)
	var score := base * mult / (ttk_ds + 20)
	score = score * 10 / (10 + dist / Fixed.SCALE)
	if near_ours:
		score = score * 3 / 2
	return score


## Shares targets out: each unit (id order) takes the best-scoring target it
## can reach whose damage quota is not full yet. `units`: [{"id", "pos",
## "reach", "dps"}]; `targets`: [{"id", "pos", "score", "ehp"}].
## Returns unit id -> target id.
static func assign_focus(units: Array, targets: Array) -> Dictionary:
	var out := {}
	if targets.is_empty():
		return out
	var assigned := {}
	for u: Dictionary in units:
		var best_id := -1
		var best := -1
		var fallback_id := -1
		var fallback := -1
		for t: Dictionary in targets:
			var gap := maxi(0, Fixed.dist(u["pos"], t["pos"]) - int(u["reach"]))
			var s := int(t["score"]) * 10 / (10 + gap / Fixed.SCALE * 2)
			if s > fallback:
				fallback = s
				fallback_id = t["id"]
			# Quota: enough damage to kill it within the window, plus a bit.
			var need := int(t["ehp"]) * 1000 * 10 / KILL_WINDOW_DS * 12 / 10
			if int(assigned.get(t["id"], 0)) >= need:
				continue
			if s > best:
				best = s
				best_id = t["id"]
		var pick := best_id if best_id >= 0 else fallback_id
		out[u["id"]] = pick
		assigned[pick] = int(assigned.get(pick, 0)) + int(u["dps"])
	return out


## Where a kiting unit at `pos` steps to, away from `threat`.
static func kite_point(pos: Vector2i, threat: Vector2i, step: int) -> Vector2i:
	var d := Fixed.dist(pos, threat)
	if d <= 0:
		return pos + Vector2i(step, 0)
	return pos + Vector2i((pos.x - threat.x) * step / d, (pos.y - threat.y) * step / d)


## Whether a ranged unit should step back now: its attack is cooling down
## for longer than the step takes and a chaser is about to reach it.
static func should_kite(cooldown_left: int, min_cooldown: int, gap_to_chaser: int, chaser_reach: int) -> bool:
	return cooldown_left > min_cooldown and gap_to_chaser <= chaser_reach + KITE_MARGIN


static func should_retreat(hp: int, max_hp: int, threshold_pct: int, threatened: bool) -> bool:
	return threshold_pct > 0 and threatened and hp * 100 < max_hp * threshold_pct


## The ally a healer should treat: lowest HP share in range, heroes count as
## a quarter more urgent; nobody above 92%. `allies`: [{"id", "hp", "max_hp",
## "hero", "in_range"}]. Returns the id or -1.
static func healer_pick(allies: Array) -> int:
	var best := -1
	var best_v := 1 << 30
	for a: Dictionary in allies:
		if not bool(a["in_range"]) or int(a["max_hp"]) <= 0:
			continue
		var pct := int(a["hp"]) * 1000 / int(a["max_hp"])
		if pct >= 920:
			continue
		if bool(a["hero"]):
			pct = pct * 3 / 4
		if pct < best_v or (pct == best_v and int(a["id"]) < best):
			best_v = pct
			best = a["id"]
	return best


## Best centre for an area spell: the point (one of `points`) with the most
## others within `radius`, if at least `min_count`. Checks at most 16 centres.
static func best_cluster(points: Array, radius: int, min_count: int) -> Variant:
	var best: Variant = null
	var best_n := min_count - 1
	for i in mini(points.size(), 16):
		var c: Vector2i = points[i]
		var n := 0
		var sum := Vector2i.ZERO
		for p: Vector2i in points:
			if Fixed.dist(c, p) <= radius:
				n += 1
				sum += p
		if n > best_n:
			best_n = n
			best = sum / n
	return best


## What an ability is for, from its data: disable_unit, nuke_unit,
## heal_unit, buff_unit, aoe_point, summon_point, heal_point, self_aoe,
## self_buff, or "" (passive, aura, toggle, burrow: not cast by micro).
static func classify(a: GameData.AbilityDef) -> String:
	if a == null or a.is_passive() or a.is_aura() or a.toggle:
		return ""
	var types := {}
	var hits_enemy := false
	var helps_ally := false
	for f: GameData.EffectDef in a.effects:
		types[f.type] = true
		if f.affects == "enemy":
			hits_enemy = true
		elif f.affects == "ally" or f.affects == "self":
			helps_ally = true
	if types.has("burrow"):
		return ""
	var heals := types.has("heal") or types.has("hot") or types.has("heal_zone")
	if a.needs_unit():
		if a.target_filter.has("ally"):
			return "heal_unit" if heals else "buff_unit"
		if types.has("stun") or types.has("root"):
			return "disable_unit"
		return "nuke_unit"
	if a.needs_point():
		if types.has("spawn_eggs") or types.has("summon"):
			return "summon_point"
		if heals:
			return "heal_point"
		return "aoe_point" if hits_enemy or a.radius > 0 else ""
	# No target: around the caster.
	if hits_enemy and a.radius > 0:
		return "self_aoe"
	if helps_ally or types.has("summon") or heals:
		return "self_buff"
	return ""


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
	var fighters: Array = []
	var candidates := {}
	var splash_near := false
	for u in members:
		if u.windup_timer > 0 or u.order == Entity.Order.CAST:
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


func _threat_reaches(t: Entity, u: Entity) -> bool:
	var td: GameData.UnitDef = bot.world.data.units.get(t.type_id)
	var reach := (td.attack_range if td != null else 0) + t.radius + u.radius + 3 * Fixed.SCALE
	return Fixed.dist(t.position, u.position) <= reach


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


# --- Healers ---

func _healer(u: Entity, members: Array[Entity], threat: Entity) -> void:
	var w = bot.world
	# Flee melee that reaches the healer: back toward the rally point.
	if threat != null and _threat_reaches(threat, u) and Fixed.dist(threat.position, u.position) <= 2 * Fixed.SCALE:
		bot.move([u], u.position + bot.toward(threat.position, u.position, 3 * Fixed.SCALE))
		return
	for ab: String in w.abilities.abilities_of(u):
		var a: GameData.AbilityDef = w.data.abilities.get(ab)
		var cls := _class_of(a)
		if cls != "heal_unit" or w.abilities.cooldown_left(u, ab) > 0:
			continue
		var allies: Array = []
		for m in members:
			allies.append({"id": m.id, "hp": m.hp, "max_hp": w.max_hp(m), "hero": w.heroes.is_hero(m),
				"in_range": Fixed.dist(m.position, u.position) <= a.range + u.radius + m.radius + 2 * Fixed.SCALE})
		var pick := healer_pick(allies)
		if pick >= 0 and bot.cast(u, ab, w.get_entity(pick)):
			return
	# Stay a little behind the most wounded ally near the front.
	var worst: Entity = null
	var worst_pct := 101
	for m in members:
		var pct: int = m.hp * 100 / maxi(1, w.max_hp(m))
		if m != u and pct < worst_pct and Fixed.dist(m.position, u.position) <= 14 * Fixed.SCALE:
			worst_pct = pct
			worst = m
	if worst != null and worst_pct < 90 and Fixed.dist(worst.position, u.position) > 4 * Fixed.SCALE \
			and u.order != Entity.Order.MOVE:
		bot.move([u], worst.position + bot.toward(worst.position, bot.terrain.rally, 2 * Fixed.SCALE))


# --- Abilities ---

func _class_of(a: GameData.AbilityDef) -> String:
	if a == null:
		return ""
	if not _ability_class.has(a.id):
		_ability_class[a.id] = classify(a)
	return _ability_class[a.id]


## Casts one of a unit's abilities if a good use exists now. True if cast.
func _cast_unit_abilities(u: Entity, hostiles: Array) -> bool:
	var w = bot.world
	for ab: String in w.abilities.abilities_of(u):
		var a: GameData.AbilityDef = w.data.abilities.get(ab)
		if a == null or (a.autocast and w.abilities.autocast_on(u, ab)):
			continue
		if w.abilities.cooldown_left(u, ab) > 0 or not w.abilities.ready_error(u, ab).is_empty():
			continue
		if use_ability(u, a, hostiles):
			return true
	return false


## Picks a target for ability `a` and casts it. Shared by units and heroes.
func use_ability(u: Entity, a: GameData.AbilityDef, hostiles: Array, min_cluster := 3) -> bool:
	var w = bot.world
	var cls := _class_of(a)
	var reach := a.range + 2 * Fixed.SCALE
	match cls:
		"disable_unit", "nuke_unit":
			var best: Entity = null
			var best_s := -1
			for h: Entity in hostiles:
				if h.kind != Entity.Kind.UNIT or Fixed.dist(u.position, h.position) > reach + h.radius:
					continue
				if not w.abilities.cast_error(u, a.id, h).is_empty():
					continue
				if cls == "disable_unit" and (w.abilities.is_stunned(h) or w.abilities.is_rooted(h)):
					continue
				var hd: GameData.UnitDef = w.data.units[h.type_id]
				var s := target_score(Metrics.dps_milli(hd), AiData.role_of(hd), Metrics.ehp(h.hp, hd.armor),
					20000, Fixed.dist(u.position, h.position))
				if s > best_s:
					best_s = s
					best = h
			return best != null and bot.cast(u, a.id, best)
		"aoe_point":
			var pts: Array = []
			for h: Entity in hostiles:
				if h.kind == Entity.Kind.UNIT and Fixed.dist(u.position, h.position) <= reach + a.radius:
					pts.append(h.position)
			var c: Variant = best_cluster(pts, maxi(a.radius, Fixed.SCALE), min_cluster)
			return c != null and bot.cast(u, a.id, null, c)
		"summon_point":
			var near := _nearest_unit(u, hostiles)
			if near == null or Fixed.dist(near.position, u.position) > 10 * Fixed.SCALE:
				return false
			return bot.cast(u, a.id, null, u.position + bot.toward(u.position, near.position, mini(a.range, 3 * Fixed.SCALE)))
		"self_aoe":
			var n := 0
			for h: Entity in hostiles:
				if h.kind == Entity.Kind.UNIT and Fixed.dist(u.position, h.position) <= a.radius + h.radius:
					n += 1
			return n >= min_cluster and bot.cast(u, a.id)
		"self_buff":
			var n := 0
			for h: Entity in hostiles:
				if h.kind == Entity.Kind.UNIT and Fixed.dist(u.position, h.position) <= 8 * Fixed.SCALE:
					n += 1
			return n >= min_cluster and bot.cast(u, a.id)
		"heal_point":
			return false  # autocast handles heal zones
	return false


func _nearest_unit(u: Entity, list: Array) -> Entity:
	var best: Entity = null
	var best_d := 1 << 40
	for h: Entity in list:
		if h.kind != Entity.Kind.UNIT:
			continue
		var dd := Fixed.dist(u.position, h.position)
		if dd < best_d:
			best_d = dd
			best = h
	return best
