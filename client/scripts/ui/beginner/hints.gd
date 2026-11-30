## Contextual hints from data/hints.json as small message toasts (never
## blocking; off by default, opt-in in Options > Help), each shown once ever (remembered
## in [hints] shown): the first time its trigger fires it appears as the HUD
## message for its seconds. Checked once a second; one hint at a time.
##   supply_almost_full  used >= cap - 2 (and under the hard cap)
##   idle_workers        an idle worker for 8 s
##   base_upgrade_ready  a T1 main base whose upgrade the player can afford
##   hero_ready          no hero yet and a hero the main base can summon now
##   tab_groups          a selection with two or more subgroups
##   follow              four minutes in, with own units selected
extends Node

const Entity = preload("res://sim/entity.gd")
const World = preload("res://sim/world.gd")
const GameData = preload("res://sim/game_data.gd")
const IdleWorkers = preload("res://scripts/idle_workers.gd")
const DataLoader = preload("res://sim/data_loader.gd")
const Settings = preload("beginner_settings.gd")

const GAP := 12.0

var g: Node
var hints: Array = []
## Settings file (tests point it elsewhere).
var file := ""
var _t := 0.0
var _quiet := 0.0
var _idle_since := -1.0


static func attach(game: Node) -> Node:
	if not Settings.allowed(game) or not Settings.hints_on():
		return null
	var h := new()
	h.name = "Hints"
	h.g = game
	h.hints = load_hints(DataLoader.default_data_dir().path_join("hints.json"))
	game.add_child(h)
	return h


static func load_hints(path: String) -> Array:
	if not FileAccess.file_exists(path):
		return []
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return v if v is Array else []


func _process(delta: float) -> void:
	_quiet -= delta
	_t -= delta
	if _t > 0.0 or g.world == null or g.world.game_over:
		return
	_t = 1.0
	if _quiet > 0.0:
		return
	for h: Dictionary in hints:
		if Settings.was_shown(str(h.get("id", "")), file):
			continue
		if fires(str(h.get("trigger", ""))):
			show_hint(h)
			return


func show_hint(h: Dictionary) -> void:
	Settings.mark_shown(str(h["id"]), file)
	var secs := float(h.get("seconds", 7.0))
	g.hud.show_message("Tip: " + str(h["text"]), secs)
	_quiet = secs + GAP


func fires(trigger: String) -> bool:
	var w: World = g.world
	var p: int = g.LOCAL_PLAYER
	match trigger:
		"supply_almost_full":
			var cap := w.supply_cap(p)
			return cap > 0 and w.supply_used(p) >= cap - 2 and w.tick > 30 * World.TICK_RATE
		"idle_workers":
			var now := w.tick / float(World.TICK_RATE)
			if IdleWorkers.list(w, p).is_empty():
				_idle_since = -1.0
				return false
			if _idle_since < 0.0:
				_idle_since = now
			return now - _idle_since >= 8.0 and now > 20.0
		"base_upgrade_ready":
			for e: Entity in w.entities():
				if e.alive and e.owner == p and e.kind == Entity.Kind.BUILDING and not e.constructing:
					var d: GameData.BuildingDef = w.data.buildings[e.type_id]
					if d.base_tier == 1 and not d.upgrades_to.is_empty() and w._can_afford(p, w.data.buildings[d.upgrades_to].cost):
						return true
			return false
		"hero_ready":
			if not w.heroes.owned_types(p).is_empty():
				return false
			for e: Entity in w.entities():
				if e.alive and e.owner == p and e.kind == Entity.Kind.BUILDING and not e.constructing:
					for u: String in w.data.buildings[e.type_id].produces:
						if w.data.heroes.has(u) and w.heroes.summon_error(p, e, u).is_empty() \
								and w._can_afford(p, w.data.units[u].cost):
							return true
			return false
		"tab_groups":
			return g.selection.subgroup_types().size() >= 2
		"follow":
			return w.tick > 240 * World.TICK_RATE and g.selection.is_commandable() and g.selection.ids.size() >= 2
	return false
