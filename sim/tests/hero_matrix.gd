## Hero duel matrix (balance harness, headless, deterministic):
##   godot --headless --path client -s res://sim/tests/hero_matrix.gd [-- quick] [-- only=<hero_id>]
## Every hero meets every other hero at levels 1, 5 and 10, twice per
## level (each side of the field once): a pure hero duel and hero + army vs
## hero + army (the same mirrored army each side, so the cost is equal and
## only the hero differs). A scripted, deterministic cast policy fires every
## ready ability. Exits 1 when any hero's overall score is above 65% or below
## 35% of its games ("quick" plays one side per pairing and no army games).
## Heavy: run it on purpose, not from run_tests.gd.
extends SceneTree

const DataLoader = preload("res://sim/data_loader.gd")
const GameData = preload("res://sim/game_data.gd")
const World = preload("res://sim/world.gd")
const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")
const Fixed = preload("res://sim/fixed.gd")

const LEVELS: Array[int] = [1, 5, 10]
const DUEL_SECONDS := 60
const ARMY_SECONDS := 75
## Mirrored escort for army games: identical for both sides.
const ARMY: Array[String] = ["ant_soldier", "ant_soldier", "ant_soldier", "ant_spitter", "ant_spitter"]
const POLICY_EVERY := 5
const MIN_PCT := 35
const MAX_PCT := 65

var data: GameData
## hero id -> [points (half-points: win 2, draw 1), games]
var score: Dictionary = {}
var by_mode: Dictionary = {}


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var quick := args.has("quick")
	var only := ""
	for a in args:
		if a.begins_with("only="):
			only = a.substr(5)
	data = DataLoader.load_dir(DataLoader.default_data_dir())
	if not data.is_valid():
		printerr("data invalid: %s" % [data.errors])
		quit(1)
		return
	var ids: Array[String] = []
	for k: String in data.heroes:
		if (data.heroes[k] as GameData.HeroDef).id == k:
			ids.append(k)
	ids.sort()
	for k in ids:
		score[k] = [0, 0]
	var modes: Array[String] = ["duel"] if quick else ["duel", "army"]
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			if not only.is_empty() and ids[i] != only and ids[j] != only:
				continue
			for lvl in LEVELS:
				for mode in modes:
					var sides: Array = [[ids[i], ids[j]]] if quick else [[ids[i], ids[j]], [ids[j], ids[i]]]
					for s: Array in sides:
						var r := fight(s[0], s[1], lvl, mode)
						_record(s[0], s[1], r, "%s L%d" % [mode, lvl])
	quit(_report())


## Half-points for hero `a` (player 0): 2 win, 1 draw, 0 loss.
func fight(a: String, b: String, lvl: int, mode: String) -> int:
	var w := World.new(data, 7, 2)
	for p in 2:
		w.add_resources(p, {"food": 99999, "minerals": 99999})
	var ha := _hero(w, a, 0, Vector2(-5, 0), lvl)
	var hb := _hero(w, b, 1, Vector2(5, 0), lvl)
	var side: Array = [[ha], [hb]]
	if mode == "army":
		for k in ARMY.size():
			var y := float(k - ARMY.size() / 2) * 1.6
			side[0].append(w.spawn_unit(ARMY[k], 0, _at(-8, y)))
			side[1].append(w.spawn_unit(ARMY[k], 1, _at(8, y)))
	var limit := (ARMY_SECONDS if mode == "army" else DUEL_SECONDS) * Fixed.TICK_RATE
	for t in limit:
		if t % POLICY_EVERY == 0:
			for p in 2:
				_policy(w, p, side[p], side[1 - p])
		w.step()
		var a_out := _out(w, side[0], mode)
		var b_out := _out(w, side[1], mode)
		if a_out or b_out:
			return 1 if a_out and b_out else (0 if a_out else 2)
	# Timeout: the side with the larger share of its HP left wins, within 5% a draw.
	var fa := _hp_share(w, side[0])
	var fb := _hp_share(w, side[1])
	if absi(fa - fb) <= 50:
		return 1
	return 2 if fa > fb else 0


## Duel: out when the hero is dead. Army: out when nothing of the side lives.
func _out(w: World, units: Array, mode: String) -> bool:
	if mode == "duel":
		return not (units[0] as Entity).alive
	for u: Entity in units:
		if u.alive:
			return false
	return true


## Remaining HP share in permille over the side's starting units.
func _hp_share(w: World, units: Array) -> int:
	var total := 0
	for u: Entity in units:
		if u.alive:
			total += u.hp * 1000 / maxi(1, w.abilities.max_hp(u))
	return total / maxi(1, units.size())


func _at(x: float, y: float) -> Vector2i:
	return Vector2i(Fixed.from_float(x), Fixed.from_float(y))


## Spawns a hero at `lvl` with a fixed skill build: the ultimate whenever it
## can rank, otherwise the lowest-ranked of Q, W, E (in that order); choice
## unlocks take their first option. Full HP and mana.
func _hero(w: World, id: String, owner: int, pos: Vector2, lvl: int) -> Entity:
	var e := w.spawn_unit(id, owner, _at(pos.x, pos.y))
	var h: GameData.HeroDef = data.heroes[id]
	w.heroes.add_xp(e, h.xp_for_level(lvl))
	var r = w.heroes.record_of(e)
	while r.points > 0:
		var pick := ""
		if w.heroes.learn_error(e, h.abilities[3]).is_empty():
			pick = h.abilities[3]
		else:
			var best := 99
			for i in 3:
				var ab := h.abilities[i]
				var rank: int = r.learned.get(ab, 0)
				if rank < best and w.heroes.learn_error(e, ab).is_empty():
					best = rank
					pick = ab
		if pick.is_empty():
			break
		w.heroes.learn(e, pick)
	for u: Dictionary in h.unlocks:
		if u["kind"] == "choice" and w.heroes.learn_error(e, u["options"][0]).is_empty():
			w.heroes.learn(e, u["options"][0])
	e.hp = w.abilities.max_hp(e)
	e.ability_state.mana_milli = w.abilities.max_mana(e) * 1000
	return e


## Deterministic bot: every unit with abilities casts the first ready one
## that has a sensible target; idle units attack (the enemy hero first).
func _policy(w: World, owner: int, mine: Array, theirs: Array) -> void:
	var foe_hero: Entity = theirs[0] if (theirs[0] as Entity).alive else null
	for u: Entity in mine:
		if not u.alive or u.order == Entity.Order.CAST:
			continue
		if u.ability_state != null and _try_cast(w, u, owner, mine, theirs):
			continue
		if u.order == Entity.Order.IDLE:
			var tgt := foe_hero if foe_hero != null else _nearest(u, theirs)
			if tgt != null:
				w.issue(Command.attack(w.tick, owner, [u.id] as Array[int], tgt.id))


func _try_cast(w: World, u: Entity, owner: int, mine: Array, theirs: Array) -> bool:
	for ab in w.abilities.abilities_of(u):
		var a: GameData.AbilityDef = data.abilities.get(ab)
		if a == null or a.is_aura() or a.is_passive() or a.toggle or w.abilities.level_of(u, ab) <= 0:
			continue
		if not w.abilities.ready_error(u, ab).is_empty():
			continue
		var reach := a.range + Fixed.from_float(3.0)
		var heals := _has_effect(a, ["heal", "hot", "heal_zone"]) and _main_affects(a) != "enemy"
		var foe := _nearest(u, theirs)
		if foe == null:
			return false
		var foe_d := Fixed.dist(u.position, foe.position)
		var hurt := _most_hurt(w, mine)
		if a.target == "unit":
			if _main_affects(a) == "ally":
				if hurt != null and Fixed.dist(u.position, hurt.position) <= reach:
					w.issue(Command.cast(w.tick, owner, [u.id] as Array[int], ab, hurt.id))
					return true
			elif foe_d <= reach:
				var t: Entity = theirs[0] if (theirs[0] as Entity).alive \
					and Fixed.dist(u.position, (theirs[0] as Entity).position) <= reach else foe
				w.issue(Command.cast(w.tick, owner, [u.id] as Array[int], ab, t.id))
				return true
		elif a.target == "point":
			if heals:
				if hurt != null and Fixed.dist(u.position, hurt.position) <= reach:
					w.issue(Command.cast(w.tick, owner, [u.id] as Array[int], ab, -1, hurt.position))
					return true
			elif _has_effect(a, ["spawn_eggs", "summon"]) or foe_d <= reach:
				var aim: Vector2i = foe.position if foe_d <= reach else u.position
				w.issue(Command.cast(w.tick, owner, [u.id] as Array[int], ab, -1, aim))
				return true
		else:
			var zone := maxi(a.radius, Fixed.from_float(2.5))
			if heals and hurt == null:
				continue
			if heals or foe_d <= (zone if _main_affects(a) == "enemy" else Fixed.from_float(6.0)):
				w.issue(Command.cast(w.tick, owner, [u.id] as Array[int], ab))
				return true
	return false


func _has_effect(a: GameData.AbilityDef, types: Array) -> bool:
	for f in a.effects:
		if types.has(f.type):
			return true
	return false


func _main_affects(a: GameData.AbilityDef) -> String:
	if a.target_filter.has("ally"):
		return "ally"
	if a.target_filter.has("enemy"):
		return "enemy"
	for f in a.effects:
		if f.affects != "self":
			return f.affects
	return "self"


func _nearest(u: Entity, units: Array) -> Entity:
	var best: Entity = null
	var bd := 0
	for t: Entity in units:
		if t.alive and not t.burrowed:
			var d := Fixed.dist(u.position, t.position)
			if best == null or d < bd:
				best = t
				bd = d
	return best


## The living ally with the lowest HP share under 75%, or null.
func _most_hurt(w: World, units: Array) -> Entity:
	var best: Entity = null
	var bp := 750
	for t: Entity in units:
		if t.alive:
			var p := t.hp * 1000 / maxi(1, w.abilities.max_hp(t))
			if p < bp:
				best = t
				bp = p
	return best


func _record(a: String, b: String, half_points: int, mode: String) -> void:
	score[a][0] += half_points
	score[a][1] += 2
	score[b][0] += 2 - half_points
	score[b][1] += 2
	for pair in [[a, half_points], [b, 2 - half_points]]:
		var key := "%s|%s" % [pair[0], mode]
		var cell: Array = by_mode.get(key, [0, 0])
		cell[0] += pair[1]
		cell[1] += 2
		by_mode[key] = cell


func _report() -> int:
	var bad := 0
	var ids := score.keys()
	ids.sort()
	print("hero matrix: score % (win = 100, draw = 50), band %d..%d" % [MIN_PCT, MAX_PCT])
	for id: String in ids:
		var s: Array = score[id]
		if s[1] == 0:
			continue
		var pct: int = s[0] * 100 / s[1]
		var cols: Array[String] = []
		for key: String in by_mode:
			if key.begins_with(id + "|"):
				var c: Array = by_mode[key]
				cols.append("%s %d" % [key.substr(id.length() + 1), c[0] * 100 / c[1]])
		cols.sort()
		var flag := ""
		if pct > MAX_PCT or pct < MIN_PCT:
			flag = "  <-- OUT OF BAND"
			bad += 1
		print("  %-36s %3d%%  (%s)%s" % [id, pct, ", ".join(cols), flag])
	print("hero matrix: %s" % ("ok" if bad == 0 else "%d hero(es) out of band" % bad))
	return 0 if bad == 0 else 1
