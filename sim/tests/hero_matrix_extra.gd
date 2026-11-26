## Hero balance matrix for the extra hero pool (docs/HEROES.md, "Extra heroes"):
##   godot --headless --path client -s res://sim/tests/hero_matrix_extra.gd [-- options]
## Round-robin duels of every hero against every other at levels 1, 5 and 10, then equal-cost
## hero-plus-army fights (the same reference army on both sides, so the hero decides it). Each
## pairing runs twice with the sides swapped. A win is 1, a draw 0.5. Heroes level up, spend
## their points (ultimate first, then the lowest regular rank), take the first option of every
## choice, start with full mana and cast whatever is ready on the nearest enemy (or on
## themselves for ally spells) every few ticks.
## Exits 1 when a hero of the extra pool (EXTRA, or every hero with --all) is outside
## [MIN_RATE, MAX_RATE] in any cell, else 0.
## Options: --levels 1,5,10  --modes duel,army  --only hero_a,hero_b  --json <path>  --all
extends SceneTree

const DataLoader = preload("res://sim/data_loader.gd")
const GameData = preload("res://sim/game_data.gd")
const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Command = preload("res://sim/command.gd")
const Fixed = preload("res://sim/fixed.gd")
const Balance = preload("res://sim/balance.gd")

const MIN_RATE := 35.0
const MAX_RATE := 65.0
const DUEL_GAP := 9.0
const ARMY_GAP := 14.0
const LIMIT_TICKS := 90 * Fixed.TICK_RATE
const CAST_EVERY := 5
## Equal budget per side (food + minerals): the hero plus a reference army bought with the rest.
const ARMY_BUDGET := 1500
const ARMY_UNITS: Array[String] = ["ant_soldier", "ant_spitter"]
## The heroes this branch adds; the gate applies to these.
const EXTRA: Array[String] = [
	"hero_bullet_ant", "hero_leafcutter_quartermaster", "hero_army_ant_marshal",
	"hero_trapdoor_ambusher", "hero_orb_weaver_enchantress", "hero_tarantula_champion",
	"hero_venom_lord", "hero_millipede_bulwark", "hero_stone_burrower",
	"hero_bumblebee_bruiser", "hero_royal_jelly_priestess", "hero_wasp_executioner",
	"hero_scarab_sorcerer", "hero_bombardier_artillerist", "hero_hercules_titan",
	"hero_dragonfly_skyhunter", "hero_earwig_duelist", "hero_ladybug_warden",
	"hero_moth_illusionist", "hero_giant_wasp_queen", "hero_antlion_trapper",
]

var data: GameData


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var levels := _int_list(_arg(args, "--levels", "1,5,10"))
	var modes := _arg(args, "--modes", "duel,army").split(",")
	var only := _arg(args, "--only", "")
	var json_path := _arg(args, "--json", "")
	var gate_all := args.has("--all")
	data = DataLoader.load_dir(DataLoader.default_data_dir())
	if not data.is_valid():
		printerr("data invalid: %s" % [data.errors])
		quit(1)
		return
	var pool := _pool()
	var focus: Array[String] = []
	if not only.is_empty():
		focus.assign(only.split(","))
	var report := {}
	var failures: Array[String] = []
	for mode in modes:
		for lvl in levels:
			var rates := _round_robin(pool, focus, lvl, mode)
			report["%s_%d" % [mode, lvl]] = rates
			print("\n## %s, level %d (win %% over %d heroes, both sides)\n" % [mode, lvl, pool.size() - 1])
			var ids := rates.keys()
			ids.sort_custom(func(a, b): return rates[a] > rates[b])
			for id: String in ids:
				var gated := gate_all or EXTRA.has(id)
				var bad: bool = gated and (rates[id] < MIN_RATE or rates[id] > MAX_RATE)
				print("  %-34s %5.1f%s" % [id, rates[id], "  <-- out of band" if bad else ""])
				if bad:
					failures.append("%s %s L%d: %.1f%%" % [id, mode, lvl, rates[id]])
	if not json_path.is_empty():
		var f := FileAccess.open(json_path, FileAccess.WRITE)
		f.store_string(JSON.stringify(report, "  "))
	if failures.is_empty():
		print("\nhero matrix (extra): ok, every gated hero within %d-%d%%" % [MIN_RATE, MAX_RATE])
		quit(0)
	else:
		print("\nhero matrix (extra): %d cell(s) out of band:\n  %s" % [failures.size(), "\n  ".join(failures)])
		quit(1)


## Base heroes only (forms are registered under their own ids too).
func _pool() -> Array[String]:
	var out: Array[String] = []
	for id: String in data.heroes:
		if (data.heroes[id] as GameData.HeroDef).id == id:
			out.append(id)
	out.sort()
	return out


## Win percent per hero. With `focus`, only pairings that involve a focus hero run, and only
## those heroes get a rate (fast re-checks while tuning one hero).
func _round_robin(pool: Array[String], focus: Array[String], lvl: int, mode: String) -> Dictionary:
	var score := {}
	var games := {}
	for id in pool:
		score[id] = 0.0
		games[id] = 0
	for i in pool.size():
		for j in range(i + 1, pool.size()):
			var a := pool[i]
			var b := pool[j]
			if not focus.is_empty() and not focus.has(a) and not focus.has(b):
				continue
			for swap in 2:
				var left := a if swap == 0 else b
				var right := b if swap == 0 else a
				var r := _fight(left, right, lvl, mode, 1 + i * 131 + j * 7 + swap)
				score[left] += r
				score[right] += 1.0 - r
				games[left] += 1
				games[right] += 1
	var rates := {}
	for id in pool:
		if games[id] > 0 and (focus.is_empty() or focus.has(id)):
			rates[id] = 100.0 * score[id] / games[id]
	return rates


## 1 = left wins, 0 = right wins, 0.5 = draw (both alive at the limit with HP within 5%).
func _fight(left: String, right: String, lvl: int, mode: String, seed_value: int) -> float:
	var w := World.new(data, seed_value, 2)
	w.add_resources(0, {"food": 99999, "minerals": 99999})
	w.add_resources(1, {"food": 99999, "minerals": 99999})
	var gap := DUEL_GAP if mode == "duel" else ARMY_GAP
	var heroes: Array[Entity] = [
		_spawn_hero(w, left, 0, _at(0.0, 0.0), lvl), _spawn_hero(w, right, 1, _at(gap, 0.0), lvl)]
	if mode == "army":
		for p in 2:
			_spawn_army(w, p, heroes[p].type_id, _at(-2.0 if p == 0 else gap + 2.0, 0.0))
		for p in 2:
			var ids: Array[int] = []
			for e in w.entities():
				if e.alive and e.owner == p and e.is_unit() and e != heroes[p]:
					ids.append(e.id)
			w.issue(Command.attack_move(w.tick, p, ids, heroes[1 - p].position))
	for p in 2:
		w.issue(Command.attack(w.tick, p, [heroes[p].id] as Array[int], heroes[1 - p].id))
	for t in LIMIT_TICKS:
		w.step()
		var dead := [_side_dead(w, 0, heroes[0], mode), _side_dead(w, 1, heroes[1], mode)]
		if dead[0] or dead[1]:
			if dead[0] and dead[1]:
				return 0.5
			return 0.0 if dead[0] else 1.0
		if t % CAST_EVERY == 0:
			for p in 2:
				_think(w, heroes[p], p, mode)
	var hp := [_side_hp_pct(w, 0, heroes[0], mode), _side_hp_pct(w, 1, heroes[1], mode)]
	if absf(hp[0] - hp[1]) < 5.0:
		return 0.5
	return 1.0 if hp[0] > hp[1] else 0.0


## Either mode: the hero's death decides the fight (in army fights the armies only support it).
func _side_dead(_w: World, _p: int, hero: Entity, _mode: String) -> bool:
	return not hero.alive


func _side_hp_pct(w: World, p: int, hero: Entity, mode: String) -> float:
	if mode == "duel":
		return 100.0 * hero.hp / maxi(1, w.max_hp(hero))
	var hp := 0
	var mx := 0
	for e in w.entities():
		if e.alive and e.owner == p and e.is_unit():
			hp += e.hp
			mx += w.max_hp(e)
	return 100.0 * hp / maxi(1, mx)


func _spawn_hero(w: World, id: String, p: int, pos: Vector2i, lvl: int) -> Entity:
	var e := w.spawn_unit(id, p, pos)
	var h: GameData.HeroDef = data.heroes[id]
	if lvl > 1:
		w.heroes.add_xp(e, h.xp_for_level(lvl))
	_spend_points(w, e, h)
	e.hp = w.max_hp(e)
	e.ability_state.mana_milli = w.abilities.max_mana(e) * 1000
	return e


## Ultimate whenever possible, then the regular ability with the lowest rank (first wins ties);
## every choice takes its first option.
func _spend_points(w: World, e: Entity, h: GameData.HeroDef) -> void:
	for u: Dictionary in h.unlocks:
		if u["kind"] == "choice" and w.heroes.learn_error(e, u["options"][0]).is_empty():
			w.heroes.learn(e, u["options"][0])
	var regular := h.abilities.slice(0, h.abilities.size() - 1)
	var ult: String = h.abilities[-1]
	while true:
		if w.heroes.learn_error(e, ult).is_empty():
			w.heroes.learn(e, ult)
			continue
		var best := ""
		for ab: String in regular:
			if w.heroes.learn_error(e, ab).is_empty() \
					and (best.is_empty() or w.abilities.level_of(e, ab) < w.abilities.level_of(e, best)):
				best = ab
		if best.is_empty():
			return
		w.heroes.learn(e, best)


func _spawn_army(w: World, p: int, hero_id: String, at: Vector2i) -> void:
	var c := Balance.cost_sum(data.units[hero_id].cost)
	var left := ARMY_BUDGET - c
	var k := 0
	while true:
		var uid := ARMY_UNITS[k % ARMY_UNITS.size()]
		var uc := Balance.cost_sum(Balance.total_cost(data, uid))
		if uc > left:
			break
		left -= uc
		w.spawn_unit(uid, p, w.free_spot_for(uid, at + _at(0.0, float((k % 6) - 3) * 1.2)))
		k += 1


## Casts the first ready ability: enemy spells on the hero's current target (or the nearest
## enemy), ally spells on the hero itself; then goes back to attacking.
func _think(w: World, hero: Entity, p: int, mode: String) -> void:
	if not hero.alive or w.abilities.is_stunned(hero):
		return
	if hero.order == Entity.Order.CAST:
		return
	var foe := _nearest_enemy(w, hero, p)
	if foe == null:
		return
	for ab in w.abilities.abilities_of(hero):
		var a: GameData.AbilityDef = w.abilities.def(ab)
		if a == null or a.is_aura() or a.is_passive() or a.toggle or w.abilities.level_of(hero, ab) <= 0:
			continue
		if not w.abilities.ready_error(hero, ab).is_empty():
			continue
		var hostile := _hostile(a)
		var dist := Fixed.to_float(Fixed.dist(hero.position, foe.position))
		if a.needs_unit():
			var t := foe if hostile else hero
			if w.abilities.cast_error(hero, ab, t).is_empty():
				w.issue(Command.cast(w.tick, p, [hero.id] as Array[int], ab, t.id))
				return
		elif a.needs_point():
			var at := foe.position if hostile else hero.position
			w.issue(Command.cast(w.tick, p, [hero.id] as Array[int], ab, -1, at))
			return
		else:
			# No-target: area spells need the enemy close, self buffs fire when the fight is on.
			var reach := Fixed.to_float(a.radius) + 1.0 if hostile and a.radius > 0 else 4.0
			if dist <= reach:
				w.issue(Command.cast(w.tick, p, [hero.id] as Array[int], ab))
				return
	if hero.order == Entity.Order.IDLE:
		w.issue(Command.attack(w.tick, p, [hero.id] as Array[int], foe.id))


func _hostile(a: GameData.AbilityDef) -> bool:
	if a.target_filter.has("enemy"):
		return true
	if a.target_filter.has("ally"):
		return false
	for f in a.effects:
		if f.affects == "enemy" or f.type == "summon":
			return true
	return false


func _nearest_enemy(w: World, hero: Entity, p: int) -> Entity:
	var best: Entity = null
	var bd := 0
	for e in w.entities():
		if e.alive and e.owner != p and e.owner >= 0 and e.is_unit() and not e.burrowed:
			var d := Fixed.dist(hero.position, e.position)
			if best == null or d < bd or (d == bd and e.id < best.id):
				best = e
				bd = d
	return best


static func _at(x: float, y: float) -> Vector2i:
	return Vector2i(Fixed.from_float(x), Fixed.from_float(y))


static func _arg(args: PackedStringArray, key: String, fallback: String) -> String:
	var i := args.find(key)
	return args[i + 1] if i >= 0 and i + 1 < args.size() else fallback


static func _int_list(s: String) -> Array[int]:
	var out: Array[int] = []
	for part in s.split(","):
		out.append(int(part))
	return out
