## The demo tour's logic: turns the tour script (tools/demo_script.json) into
## Commands on a sandbox World, tick by tick, and says where the camera should
## look and which caption to show. No rendering and no engine nodes, so the
## client plays it with a camera on top and tests run it headless.
##
## Script shape (docs/DEMO.md has the full reference):
##   {"steps": [{"time": s, "caption": "...", "camera": {"at": [x, y]} | {"follow": "label"},
##               "do": [action, ...]}, ...], "end": s}
## Actions name groups of units by label ("as" on spawn/build). A step that
## names a unit, building or ability id missing from the data is skipped
## whole, with a note, so the tour keeps working while the roster changes.
##
## Deterministic: commands are issued for the current tick from the script and
## sim events only, so the same script on the same start gives the same hash.
extends RefCounted

const Fixed = preload("fixed.gd")
const Entity = preload("entity.gd")
const Command = preload("command.gd")
const World = preload("world.gd")
const MapData = preload("map_data.gd")
const MapSetup = preload("map_setup.gd")
const GameData = preload("game_data.gd")
const Actions = preload("demo_tour_actions.gd")
const DemoCombo = preload("demo_combo.gd")

const TICK_RATE := Fixed.TICK_RATE
const DEFAULT_PLAYER := 0

var world
var steps: Array = []
var end_tick := 0
## Label -> unit/building ids (kept current through mutations).
var groups := {}
## Things skipped, in order ("step 3 (Siege): unknown unit 'x'").
var notes: Array[String] = []
var caption := ""
## {"at": Vector2} or {"follow": label}, or {} for "stay".
var camera := {}
var step_index := 0
## Client-only cues the tour wants shown ({"ui": "select" | "evolve_panel" |
## "close_panel" | "tab", "ids": Array[int]}); the client player pops them.
var ui_cues: Array[Dictionary] = []
## True while a step runs (steps it inserts go after it).
var _in_step := false
## Rejections of tour commands (unexpected; tests assert none).
var errors: Array[String] = []
## Spawns waiting for their debug_spawned event: [type|owner, label].
var pending_spawns: Array = []
## Builds waiting for their site: [type, fixed pos, label].
var pending_sites: Array = []


func _init(w, script: Dictionary) -> void:
	world = w
	steps = script.get("steps", [])
	var last := 0.0
	for s: Dictionary in steps:
		last = maxf(last, float(s.get("time", 0.0)))
	end_tick = int(float(script.get("end", last + 5.0)) * TICK_RATE)
	# Headless (a bare World has fog off): a script that plays with fog turns
	# it on, so its fog scene and reveals behave as in the client.
	if script.has("fog") and w.vision.mode == "off":
		w.configure_fog({"mode": str(script["fog"]), "allow_reveal": true, "reveal_map": true})


func done() -> bool:
	return world.tick >= end_tick and step_index >= steps.size()


## Call before each world.step(): issues the commands of every step due now.
func update() -> void:
	while step_index < steps.size() and int(float(steps[step_index].get("time", 0.0)) * TICK_RATE) <= world.tick:
		_in_step = true
		_run_step(step_index, steps[step_index])
		_in_step = false
		step_index += 1


## Call after each world.step() with world.events.
func on_events(events: Array) -> void:
	for ev: Dictionary in events:
		match ev["type"]:
			"debug_spawned":
				var key := "%s|%d" % [ev["type_id"], ev["owner"]]
				for i in pending_spawns.size():
					if pending_spawns[i][0] == key:
						_add_ids(pending_spawns[i][1], ev["ids"])
						pending_spawns.remove_at(i)
						break
			"construction_started":
				var site = world.get_entity(ev["id"])
				for i in pending_sites.size():
					var p: Array = pending_sites[i]
					if site != null and site.type_id == p[0] and site.position == p[1]:
						_add_ids(p[2], [site.id])
						pending_sites.remove_at(i)
						break
			"mutated":
				for label: String in groups:
					var ids: Array = groups[label]
					var i := ids.find(ev["from_id"])
					if i >= 0:
						ids[i] = ev["to_id"]
			"rejected":
				# The tour plays player 0 and nothing else issues for it.
				if ev.get("player", -1) == DEFAULT_PLAYER:
					errors.append("tick %d: %s (%s)" % [ev["tick"], ev["reason"], ev.get("command", "")])


## Where the camera should look now (world units), or null to stay put.
func camera_point() -> Variant:
	if camera.has("at"):
		return camera["at"]
	if camera.has("follow"):
		var c := Vector2.ZERO
		var n := 0
		for id: int in alive(str(camera["follow"])):
			var e = world.get_entity(id)
			c += Vector2(Fixed.to_float(e.position.x), Fixed.to_float(e.position.y))
			n += 1
		if n > 0:
			return c / n
	return null


## Live ids of a group, in id order.
func alive(label: String) -> Array[int]:
	var out: Array[int] = []
	for id: int in groups.get(label, []):
		if world.get_entity(id) != null:
			out.append(id)
	out.sort()
	return out


func _add_ids(label: String, ids: Array) -> void:
	if label.is_empty():
		return
	if not groups.has(label):
		groups[label] = []
	for id: int in ids:
		groups[label].append(id)


## The tour's start: a sandbox World on the script's map with both start
## bases, the same way the client builds it. `factions`: player -> faction id.
static func make_world(data: GameData, map: MapData, factions: Dictionary, faction_starts: Dictionary,
		seed_value: int, species_by_player: Dictionary = {}) -> World:
	var w := World.new(data, seed_value, maxi(map.players, 2), true)
	MapSetup.populate(w, map, factions, faction_starts)
	var size := map.world_size()
	w.map_bounds = Rect2i(0, 0, Fixed.from_float(size.x), Fixed.from_float(size.y))
	return w


## Script -> {player: faction id}: species picks ("red_ants") play their faction.
static func factions_of(data: GameData, script: Dictionary) -> Dictionary:
	var out := {}
	for p: int in 2:
		var pick := str(script.get("you" if p == 0 else "ai", "ants" if p == 0 else "spiders"))
		out[p] = str(data.species[pick]) if data.species.has(pick) else pick
	return out


## Script -> {player: species id or ""}, as the client passes to populate().
static func species_of(data: GameData, script: Dictionary) -> Dictionary:
	var out := {}
	for p: int in 2:
		var pick := str(script.get("you" if p == 0 else "ai", ""))
		out[p] = pick if data.species.has(pick) else ""
	return out


# --- Steps ---

func _run_step(index: int, s: Dictionary) -> void:
	var missing := missing_ids(s)
	if not missing.is_empty():
		notes.append("step %d (%s): skipped, %s" % [index, str(s.get("caption", "")).left(40), missing])
		return
	if s.has("caption"):
		caption = str(s["caption"])
	if s.has("camera"):
		var cam: Dictionary = s["camera"]
		if cam.has("at"):
			camera = {"at": Vector2(float(cam["at"][0]), float(cam["at"][1]))}
		elif cam.has("follow"):
			camera = {"follow": str(cam["follow"])}
	for a: Dictionary in s.get("do", []):
		_run_action(index, a)


## Data ids a step needs that the loaded data lacks, as "unknown unit 'x'"
## (empty when the step can run).
func missing_ids(s: Dictionary) -> String:
	var d = world.data
	for a: Dictionary in s.get("do", []):
		for k: String in ["spawn", "build"]:
			if a.has(k) and not d.units.has(a[k]) and not d.buildings.has(a[k]):
				return "unknown unit or building '%s'" % a[k]
		if a.has("mutate") and not d.mutations.has(a["mutate"]):
			return "unknown mutation '%s'" % a["mutate"]
		for k: String in ["cast", "learn", "autocast"]:
			if a.has(k) and not d.abilities.has(a[k]):
				return "unknown ability '%s'" % a[k]
		if a.has("needs"):
			for id: String in a["needs"]:
				if not d.units.has(id) and not d.buildings.has(id) and not d.abilities.has(id):
					return "unknown id '%s'" % id
		if a.has("combo"):
			var why := DemoCombo.missing(d, str(a["combo"]))
			if not why.is_empty():
				return why
	if s.has("needs"):
		for id: String in s["needs"]:
			if not d.units.has(id) and not d.buildings.has(id) and not d.abilities.has(id):
				return "unknown id '%s'" % id
	return ""


func _run_action(index: int, a: Dictionary) -> void:
	Actions.run(self, index, a)


## Inserts generated steps (combos) among the steps still to come, by time.
func insert_steps(more: Array) -> void:
	for st: Dictionary in more:
		var j := mini(step_index + (1 if _in_step else 0), steps.size())
		while j < steps.size() and float(steps[j].get("time", 0.0)) <= float(st["time"]):
			j += 1
		steps.insert(j, st)
