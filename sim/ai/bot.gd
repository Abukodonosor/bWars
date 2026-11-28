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
## world.step(). Same think() interface the placeholder skirmish AI had.
extends "bot_orders.gd"

const Rng = preload("../rng.gd")
const AiData = preload("ai_data.gd")
const Perception = preload("perception.gd")
const Economy = preload("economy.gd")
const Production = preload("production.gd")
const Army = preload("army.gd")
const Micro = preload("micro.gd")
const HeroControl = preload("hero_control.gd")
const Scouting = preload("scouting.gd")
const Terrain = preload("terrain.gd")
const Watchdog = preload("watchdog.gd")

var faction := ""
var species := ""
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

var perception: Perception
var economy: Economy
var production: Production
var army: Army
var micro: Micro
var hero: HeroControl
var scouting: Scouting
var terrain: Terrain
var watchdog: Watchdog


var _next_run: Dictionary = {}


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
	watchdog = Watchdog.new(self)
	debug_log.enabled = bool(opts.get("log", false))
	debug_log.add(w.tick, "start", "player %d %s%s, %s / %s, enemy start %s" % [p, faction,
		"" if species.is_empty() else " (%s)" % species, difficulty_id, personality_id, enemy_start])
	# Stagger the managers (and the two players) so their work lands on
	# different ticks.
	var t0: int = w.tick + p
	_next_run = {"econ": t0 + 1, "prod": t0 + 2, "army": t0 + 3, "micro": t0 + 4, "scout": t0 + 5, "watch": t0 + 6}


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
		if e.alive and e.owner >= 0 and not world.allied(e.owner, player) and e.kind == Entity.Kind.BUILDING:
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
	if t >= int(_next_run["watch"]):
		_next_run["watch"] = t + Watchdog.CHECK_TICKS
		_refresh()
		watchdog.check()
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
					debug_log.add(world.tick, "REJECTED", "%s: %s" % [ev.get("command", ""), ev.get("reason", "")])
					stats["rejected"] += 1
					var r := str(ev.get("reason", ""))
					stats["reasons"][r] = int(stats["reasons"].get(r, 0)) + 1
					stats["last_rejected"] = "%s: %s" % [ev.get("command", ""), r]
			"died":
				if int(ev.get("owner", -1)) != player:
					perception.on_died(int(ev["id"]), ev["pos"])

