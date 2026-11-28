## Micro's pure scoring rules (static, unit-tested in sim/tests/test_bot_micro.gd):
## target value, focus sharing, kiting, retreat, healer choice, clusters and
## ability classes. micro.gd extends this and runs them on live units.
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

# --- Pure scoring (tested in sim/tests/test_bot_micro.gd) ---

## How much a target is worth hitting now. Higher = sooner.
## `threat_milli` is its DPS x1000, `ehp_now` its effective HP left,
## `group_dps_milli` what our nearby units deal, `dist` fixed-point from us.
static func target_score(threat_milli: int, role: String, ehp_now: int, group_dps_milli: int, dist: int,
		near_ours := false, harassing := false) -> int:
	# A healer's or support's worth is what it keeps alive (Metrics.SUPPORT_DPS),
	# not its own (token) attack.
	var floor_milli := Metrics.SUPPORT_DPS * 1000 if role == "healer" or role == "support" else 4000
	var base := maxi(threat_milli, floor_milli)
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
