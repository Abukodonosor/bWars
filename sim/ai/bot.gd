## The combat bot: plays a full 1v1 through Commands only, like a human or a
## network peer, so it can never bend sim rules (docs/BOT.md).
##
## Engine-free and deterministic: it reads the World, never writes it, iterates
## in id order, uses integer math and its own seeded Rng. Same seed, same
## options, same commands.
##
## Work is spread over ticks: each manager runs on its own interval (from the
## difficulty), staggered by player, and every tick has a command budget
## (commands_per_tick, the bot's APM). Nothing scans all pairs of entities:
## hostiles are bucketed (Snapshot.hostiles_near) and per-unit work is bounded.
##
## Usage: bot = Bot.new(world, player, {"difficulty": "hard", "personality":
## "rusher", "enemy_start": pos}); then call bot.think() once per tick, before
## world.step(). Same interface as the old editor/playtest/skirmish_ai.gd.
extends RefCounted

const Fixed = preload("../fixed.gd")
const GameData = preload("../game_data.gd")
const Entity = preload("../entity.gd")
const Command = preload("../command.gd")
const Rng = preload("../rng.gd")
const AiData = preload("ai_data.gd")
const Snapshot = preload("snapshot.gd")
const Perception = preload("perception.gd")
const Economy = preload("economy.gd")
const Production = preload("production.gd")
const Army = preload("army.gd")
const Micro = preload("micro.gd")
const HeroControl = preload("hero_control.gd")
const Scouting = preload("scouting.gd")
const Terrain = preload("terrain.gd")

var world
var player := 0
var faction := ""
var species := ""
var difficulty: Dictionary = {}
var personality: Dictionary = {}
var plan: Dictionary = {}
var difficulty_id := ""
var personality_id := ""
var rng: Rng
## Where this player and the enemy started (fixed-point).
var start := Vector2i.ZERO
var enemy_start := Vector2i.ZERO
## Optional map height lookup (world units in, height out) for high ground.
var height_at: Callable

var snap := Snapshot.new()
var perception: Perception
var economy: Economy
var production: Production
var army: Army
var micro: Micro
var hero: HeroControl
var scouting: Scouting
var terrain: Terrain

## Commands left this tick (the APM budget).
var commands_left := 0
## Counters for tests and the HUD.
var stats := {"commands": 0, "rejected": 0, "reasons": {}, "last_rejected": ""}
## Short description of the last decision (HUD; same as SkirmishAI).
var last_action := "Starting up"

## Pending spending: key -> {"kind", "cost", "supply", "units", "tick", "type", "pos"}.
## Paid by the sim later (builder lays the site, worker enters the building),
## so the bot keeps the money aside until then: no order fails for lack of it.
var _jobs: Dictionary = {}
## Money set aside for the next build-order step (production leaves it alone).
var soft_reserve: Dictionary = {}
var _next_run: Dictionary = {}
var _paid_seq := 0


func _init(w, p: int, opts: Dictionary = {}) -> void:
	world = w
	player = p
	var ai_data = opts.get("ai_data")
	if ai_data == null:
		ai_data = AiData.load_dir(str(opts.get("ai_dir", "")))
	difficulty_id = str(opts.get("difficulty", AiData.DEFAULT_DIFFICULTY))
	difficulty_id = AiData.DIFFICULTY_ALIASES.get(difficulty_id, difficulty_id)
	personality_id = str(opts.get("personality", AiData.DEFAULT_PERSONALITY))
	difficulty = ai_data.difficulty(difficulty_id)
	personality = ai_data.personality(personality_id)
	species = str(opts.get("species", ""))
	faction = str(opts.get("faction", ""))
	if faction.is_empty():
		faction = _detect_faction()
	plan = ai_data.plan(faction, personality_id)
	rng = Rng.new(int(opts.get("seed", 1)) * 7919 + p * 104729 + 17)
	height_at = opts.get("height_at", Callable())
	snap.build(w, p, null)
	start = snap.main_base(w, _own_centroid())
	enemy_start = opts.get("enemy_start", _guess_enemy_start())
	perception = Perception.new(w, p, bool(difficulty["reveal_map"]))
	terrain = Terrain.new(self)
	economy = Economy.new(self)
	production = Production.new(self)
	army = Army.new(self)
	micro = Micro.new(self)
	hero = HeroControl.new(self)
	scouting = Scouting.new(self)
	# Stagger the managers (and the two players) so their work lands on
	# different ticks.
	var t0: int = w.tick + p
	_next_run = {"econ": t0 + 1, "prod": t0 + 2, "army": t0 + 3, "micro": t0 + 4, "scout": t0 + 5}


func _detect_faction() -> String:
	for e: Entity in world.entities():
		if e.alive and e.owner == player and e.kind != Entity.Kind.RESOURCE:
			var def = world.data.buildings.get(e.type_id) if e.kind == Entity.Kind.BUILDING else world.data.units.get(e.type_id)
			if def != null:
				return def.faction
	return ""


func _own_centroid() -> Vector2i:
	var sum := Vector2i.ZERO
	var n := 0
	for e: Entity in world.entities():
		if e.alive and e.owner == player:
			sum += e.position
			n += 1
	return sum / n if n > 0 else Vector2i.ZERO


## Without a map start list: the farthest enemy building, else mirror ours.
func _guess_enemy_start() -> Vector2i:
	for e: Entity in world.entities():
		if e.alive and e.owner >= 0 and e.owner != player and e.kind == Entity.Kind.BUILDING:
			return e.position
	return -start


# --- The tick ---

func think() -> void:
	if not bool(difficulty["plays"]) or world.game_over:
		return
	_read_events()
	commands_left = int(difficulty["commands_per_tick"])
	var t: int = world.tick
	if t >= int(_next_run["micro"]) and int(difficulty["micro_ticks"]) > 0:
		_next_run["micro"] = t + int(difficulty["micro_ticks"])
		_refresh()
		micro.run()
		hero.micro()
	if t >= int(_next_run["army"]):
		_next_run["army"] = t + int(difficulty["army_ticks"])
		_refresh()
		perception.remember(snap.enemies, snap.enemy_buildings, snap.creeps)
		army.think()
		if int(difficulty["micro_ticks"]) <= 0:
			hero.micro()
	if t >= int(_next_run["econ"]):
		_next_run["econ"] = t + int(difficulty["think_ticks"])
		_refresh()
		_reconcile_jobs()
		economy.think()
	if t >= int(_next_run["prod"]):
		_next_run["prod"] = t + int(difficulty["think_ticks"])
		_refresh()
		_reconcile_jobs()
		production.think()
		hero.manage()
	if t >= int(_next_run["scout"]):
		_next_run["scout"] = t + 20
		_refresh()
		scouting.think()


## Rebuilds the snapshot (and vision) once per tick, only when needed.
func _refresh() -> void:
	if snap.tick == world.tick:
		return
	var own: Array = []
	for e: Entity in world.entities():
		if e.alive and e.owner == player and e.kind != Entity.Kind.RESOURCE:
			own.append(e)
	perception.refresh_vision(own)
	snap.build(world, player, perception)


func _read_events() -> void:
	for ev: Dictionary in world.events:
		match ev["type"]:
			"rejected":
				if int(ev.get("player", -1)) == player:
					stats["rejected"] += 1
					var r := str(ev.get("reason", ""))
					stats["reasons"][r] = int(stats["reasons"].get(r, 0)) + 1
					stats["last_rejected"] = "%s: %s" % [ev.get("command", ""), r]
			"died":
				if int(ev.get("owner", -1)) != player:
					perception.on_died(int(ev["id"]), ev["pos"])


# --- Money ledger ---

func bank(res: String) -> int:
	return int(world.players[player].get(res, 0))


func reserved(res: String) -> int:
	var n := 0
	for k: String in _jobs:
		n += int(_jobs[k]["cost"].get(res, 0))
	return n


func reserved_supply() -> int:
	var n := 0
	for k: String in _jobs:
		n += int(_jobs[k]["supply"])
	return n


## What can still be spent: the bank minus pending jobs (and, unless
## `ignore_soft`, minus what the build order is saving for).
func available(res: String, ignore_soft := false) -> int:
	var n := bank(res) - reserved(res)
	if not ignore_soft:
		n -= int(soft_reserve.get(res, 0))
	return n


func can_afford(cost: Dictionary, ignore_soft := false) -> bool:
	for k: String in cost:
		if available(k, ignore_soft) < int(cost[k]):
			return false
	return true


func free_supply() -> int:
	return snap.supply_cap - snap.supply_used - reserved_supply()


func add_job(key: String, kind: String, cost: Dictionary, supply: int, units: Array, type_id := "",
		pos := Vector2i.ZERO) -> void:
	_jobs[key] = {"kind": kind, "cost": cost.duplicate(), "supply": supply, "units": units.duplicate(),
		"tick": world.tick, "type": type_id, "pos": pos}


func has_job(key: String) -> bool:
	return _jobs.has(key)


func jobs_of_kind(kind: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for k: String in _jobs:
		if _jobs[k]["kind"] == kind:
			out.append(_jobs[k])
	return out


## Drops jobs the sim has paid for (or that can no longer happen).
func _reconcile_jobs() -> void:
	for key: String in _jobs.keys():
		var j: Dictionary = _jobs[key]
		if world.tick <= int(j["tick"]):
			continue
		var pending := false
		for id: int in j["units"]:
			var u: Entity = world.get_entity(id)
			if u == null:
				continue
			if j["kind"] == "build" and u.order == Entity.Order.BUILD and u.target_id < 0 \
					and u.build_type == j["type"] and u.target_pos == j["pos"]:
				pending = true
			elif j["kind"] == "mutate" and u.order == Entity.Order.MUTATE and not u.mutating:
				pending = true
		if not pending:
			_jobs.erase(key)


## Unit ids with a pending job (builders walking, mutators walking).
func busy_unit(id: int) -> bool:
	for k: String in _jobs:
		if (_jobs[k]["units"] as Array).has(id):
			return true
	return false


# --- Commands (every one is checked first, so the sim never rejects it) ---

func commandable(u: Entity) -> bool:
	return u != null and u.alive and u.owner == player and u.is_unit() and not u.mutating and not u.in_tunnel \
		and not u.burrowed and not u.hidden


func _ids(units: Array) -> Array[int]:
	var ids: Array[int] = []
	for u: Entity in units:
		if commandable(u):
			ids.append(u.id)
	return ids


func _send(cmd) -> bool:
	if commands_left <= 0:
		return false
	commands_left -= 1
	stats["commands"] += 1
	world.issue(cmd)
	return true


func budget() -> int:
	return commands_left


func move(units: Array, pos: Vector2i, pace := false) -> bool:
	var ids := _ids(units)
	return not ids.is_empty() and _send(Command.move(world.tick, player, ids, clamp_pos(pos), false, pace))


func attack_move(units: Array, pos: Vector2i, pace := false) -> bool:
	var ids := _ids(units)
	return not ids.is_empty() and _send(Command.attack_move(world.tick, player, ids, clamp_pos(pos), false, pace))


func attack(units: Array, target: Entity) -> bool:
	var ids: Array[int] = []
	for u: Entity in units:
		if commandable(u) and world.can_attack(u, target):
			ids.append(u.id)
	return not ids.is_empty() and _send(Command.attack(world.tick, player, ids, target.id))


func gather(u: Entity, node: Entity) -> bool:
	if not commandable(u) or node == null or not node.alive or node.kind != Entity.Kind.RESOURCE:
		return false
	if not (world.data.units[u.type_id] as GameData.UnitDef).can_gather(node.resource_kind):
		return false
	return _send(Command.gather(world.tick, player, [u.id] as Array[int], node.id))


func hold(units: Array) -> bool:
	var ids := _ids(units)
	return not ids.is_empty() and _send(Command.hold(world.tick, player, ids))


## A crew places and builds `type_id` at `pos`; the money is set aside until
## the first of them lays the site.
func build(units: Array, type_id: String, pos: Vector2i) -> bool:
	var def: GameData.BuildingDef = world.data.buildings.get(type_id)
	if def == null or units.is_empty() or not can_afford(def.cost, true):
		return false
	var ids: Array[int] = []
	for u: Entity in units:
		if commandable(u) and world._build_order_error(u, type_id, pos).is_empty():
			ids.append(u.id)
	if ids.is_empty() or ids.size() > def.workers_max:
		return false
	if not _send(Command.build_group(world.tick, player, ids, type_id, pos)):
		return false
	add_job("build:%d" % ids[0], "build", def.cost, 0, ids, type_id, pos)
	last_action = "Building %s" % def.name
	return true


## Sends workers to an unfinished own site, never more than it has free slots.
func join_build(units: Array, site: Entity) -> bool:
	if site == null or not site.alive or site.owner != player or not site.constructing:
		return false
	var free := site.build_slots.count(-1)
	var ids: Array[int] = []
	for u: Entity in units:
		if ids.size() >= free:
			break
		if commandable(u) and world._can_build(u, site.type_id):
			ids.append(u.id)
	return not ids.is_empty() and _send(Command.join_build(world.tick, player, ids, site.id))


## A unit walks into `building` and mutates (`m`); money and supply are set
## aside until it is inside.
func mutate(u: Entity, building: Entity, m: GameData.MutationDef) -> bool:
	if not commandable(u) or building == null or not building.alive or building.owner != player or building.constructing:
		return false
	if m.from_unit != u.type_id or m.building != building.type_id:
		return false
	var extra: int = (world.data.units[m.to_unit] as GameData.UnitDef).supply - (world.data.units[m.from_unit] as GameData.UnitDef).supply
	if not can_afford(m.cost) or (extra > 0 and free_supply() < extra):
		return false
	if not _send(Command.mutate(world.tick, player, u.id, building.id, m.id)):
		return false
	add_job("mutate:%d" % u.id, "mutate", m.cost, maxi(extra, 0), [u.id])
	last_action = "Mutating into %s" % (world.data.units[m.to_unit] as GameData.UnitDef).name
	return true


func train(building: Entity, unit_type: String, ignore_soft := false) -> bool:
	if building == null or building.owner != player or building.constructing:
		return false
	var bd: GameData.BuildingDef = world.data.buildings[building.type_id]
	var ud: GameData.UnitDef = world.data.units.get(unit_type)
	if ud == null or not bd.produces.has(unit_type) or building.production.size() >= world.MAX_PRODUCTION:
		return false
	if not can_afford(ud.cost, ignore_soft) or free_supply() < ud.supply:
		return false
	if not world.heroes.train_error(player, unit_type).is_empty():
		return false
	if not _send(Command.train(world.tick, player, building.id, unit_type)):
		return false
	# Paid when the step applies it: hold the money until then so nothing
	# else this tick spends it twice. The snapshot sees the supply next tick.
	_paid_now(ud.cost)
	snap.supply_used += ud.supply
	last_action = "Training %s" % ud.name
	return true


## Casts an ability if the sim would accept it right now.
func cast(u: Entity, ability_id: String, target: Entity = null, pos := Vector2i.ZERO) -> bool:
	if not commandable(u):
		return false
	var a: GameData.AbilityDef = world.data.abilities.get(ability_id)
	if a == null or a.toggle:
		return false
	if not world.abilities.cast_error(u, ability_id, target).is_empty():
		return false
	if not can_afford(a.cost, true):
		return false
	var cmd = Command.cast(world.tick, player, [u.id] as Array[int], ability_id,
		target.id if target != null else -1, clamp_pos(pos))
	return _send(cmd)


func learn(hero_e: Entity, ability_id: String) -> bool:
	if not commandable(hero_e) or not world.heroes.learn_error(hero_e, ability_id).is_empty():
		return false
	return _send(Command.learn(world.tick, player, hero_e.id, ability_id))


func set_autocast(u: Entity, ability_id: String, on: bool) -> bool:
	var a: GameData.AbilityDef = world.data.abilities.get(ability_id)
	if not commandable(u) or a == null or not a.autocast or not world.abilities.abilities_of(u).has(ability_id):
		return false
	return _send(Command.autocast(world.tick, player, [u.id] as Array[int], ability_id, on))


func revive(altar: Entity, hero_type: String, cost: Dictionary) -> bool:
	if altar == null or altar.owner != player or altar.constructing or not can_afford(cost, true):
		return false
	if not _send(Command.revive(world.tick, player, altar.id, hero_type)):
		return false
	_paid_now(cost)
	return true


## Money a command pays when this tick's step runs (train, revive): held
## until the next reconcile, by which time the bank shows it.
func _paid_now(cost: Dictionary) -> void:
	_paid_seq += 1
	add_job("paid:%d" % _paid_seq, "paid", cost, 0, [])


## Keeps orders inside the map (the sim clamps nothing for us).
func clamp_pos(p: Vector2i) -> Vector2i:
	var b: Rect2i = world.map_bounds
	if b.size.x <= 0 or b.size.x >= 100_000_000:
		return p
	var m := Fixed.SCALE
	return Vector2i(clampi(p.x, b.position.x + m, b.end.x - m), clampi(p.y, b.position.y + m, b.end.y - m))


# --- Helpers shared by the managers ---

func unit_def(e: Entity) -> GameData.UnitDef:
	return world.data.units.get(e.type_id)


func is_night() -> bool:
	var dn = world.get("day_night")
	return dn != null and dn.has_method("is_night") and dn.is_night()


## Game seconds since the match began.
func seconds() -> int:
	return world.tick / Fixed.TICK_RATE


## Fixed-point direction from `a` toward `b`, scaled to `len`.
static func toward(a: Vector2i, b: Vector2i, length: int) -> Vector2i:
	var d := Fixed.dist(a, b)
	if d <= 0:
		return Vector2i.ZERO
	return Vector2i((b.x - a.x) * length / d, (b.y - a.y) * length / d)
