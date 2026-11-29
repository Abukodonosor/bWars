## Research (data/upgrades): a building researches one line at a time, level
## by level. A level costs resources and time, may require buildings and
## research ids, applies stat_mod effects to the owner's units that carry one
## of the line's affects_tags, and may unlock a research id (mutation tower
## tiers, hero Ascension, base tier gates).
## Stats: the unit stats abilities.gd reads (damage, armor, attack_speed,
## speed, max_hp, hp_regen) plus player-wide hero ones: "cooldown" (ability
## cooldowns), "revive" (revive cost and time) and "aura_radius" (world
## units, added to hero auras). Percent deltas from "mul", flat adds
## from "add" (milli). Nothing changes until a level completes, so a match
## without research keeps its exact state hashes.
extends RefCounted

const Fixed = preload("fixed.gd")
const Entity = preload("entity.gd")
const Command = preload("command.gd")

var world
## player -> {line id: completed levels}
var levels: Array[Dictionary] = []
## building id -> {"id": line, "left": ticks, "total": ticks, "player": int}
var active: Dictionary = {}


func _init(sim_world, player_count: int) -> void:
	world = sim_world
	for i in player_count:
		levels.append({})


func level_of(player: int, line: String) -> int:
	return int(levels[player].get(line, 0)) if player >= 0 and player < levels.size() else 0


## The line's level dictionaries.
func _levels(line: String) -> Array:
	var u: Dictionary = world.data.upgrades.get(line, {})
	return u.get("levels", [])


## Lines a building can research, in data order.
func lines_at(building_type: String) -> Array[String]:
	var out: Array[String] = []
	for id: String in world.data.upgrades:
		if str(world.data.upgrades[id].get("researched_at", "")) == building_type:
			out.append(id)
	return out


## Why `player` may not start the next level of `line` at `b`, or "".
func error(player: int, b: Entity, line: String) -> String:
	if b == null or b.kind != Entity.Kind.BUILDING or b.owner != player or b.constructing:
		return "research at your finished building"
	var u: Dictionary = world.data.upgrades.get(line, {})
	if u.is_empty() or str(u.get("researched_at", "")) != b.type_id:
		return "this building cannot research that"
	if active.has(b.id):
		return "already researching"
	for other: int in active:
		if active[other]["id"] == line and active[other]["player"] == player:
			return "already being researched"
	var lv := level_of(player, line)
	var ls := _levels(line)
	if lv >= ls.size():
		return "fully researched"
	var next: Dictionary = ls[lv]
	for req: String in next.get("requires", []):
		if world.data.buildings.has(req) and not world._has_finished_building(player, req):
			return "requires %s" % world.data.buildings[req].name
	for req: String in next.get("requires_research", []):
		if req.begins_with("base_tier_") and world.base_tier(player) >= int(req.trim_prefix("base_tier_")):
			continue
		if not world.research_of(player).has(req):
			return "requires %s" % req.replace("_", " ")
	if not world._can_afford(player, next.get("cost", {})):
		return "not enough resources"
	return ""


func apply(cmd: Command) -> void:
	var b: Entity = world.get_entity(cmd.target_id)
	var why := error(cmd.player, b, cmd.ability_id)
	if not why.is_empty():
		world._reject(cmd, why)
		return
	var next: Dictionary = _levels(cmd.ability_id)[level_of(cmd.player, cmd.ability_id)]
	world._pay(cmd.player, next.get("cost", {}))
	var ticks := maxi(1, Fixed.seconds_to_ticks(float(next.get("time", 30.0))))
	active[b.id] = {"id": cmd.ability_id, "left": ticks, "total": ticks, "player": cmd.player}
	world._event("research_started", {"player": cmd.player, "building": b.id, "upgrade": cmd.ability_id,
		"level": level_of(cmd.player, cmd.ability_id) + 1})


func tick() -> void:
	if active.is_empty():
		return
	var ids := active.keys()
	ids.sort()
	for bid: int in ids:
		var r: Dictionary = active[bid]
		var b: Entity = world.get_entity(bid)
		if b == null or not b.alive:
			active.erase(bid)
			continue
		r["left"] -= 1
		if r["left"] > 0:
			continue
		active.erase(bid)
		_complete(int(r["player"]), str(r["id"]))


func _complete(player: int, line: String) -> void:
	var lv := level_of(player, line) + 1
	levels[player][line] = lv
	var done: Dictionary = _levels(line)[lv - 1]
	if done.has("unlocks"):
		world.complete_research(player, str(done["unlocks"]))
	world._event("research_done", {"player": player, "upgrade": line, "level": lv})
	world.heroes.on_research(player)
	# Speed is cached on the unit: refresh it for the new level.
	for e: Entity in world.entities():
		if e.alive and e.owner == player and e.is_unit() and e.ability_state != null:
			world.abilities._derive(e)


## Progress of `b`'s research: {"id", "elapsed", "total"} or {}.
func progress(b: Entity) -> Dictionary:
	if b == null or not active.has(b.id):
		return {}
	var r: Dictionary = active[b.id]
	return {"id": r["id"], "elapsed": r["total"] - r["left"], "total": r["total"]}


## Sum of completed stat_mod effects for one stat on unit `e`: Vector2i(percent, milli add).
func unit_mods(e: Entity, stat: String) -> Vector2i:
	if e.owner < 0 or e.owner >= levels.size() or levels[e.owner].is_empty():
		return Vector2i.ZERO
	var tags: Array = world.data.units[e.type_id].tags if world.data.units.has(e.type_id) else []
	return _sum(e.owner, stat, tags)


## Player-wide stats ("cooldown", "revive"): lines whose tags include "hero".
func player_mods(player: int, stat: String) -> Vector2i:
	if player < 0 or player >= levels.size() or levels[player].is_empty():
		return Vector2i.ZERO
	return _sum(player, stat, ["hero"])


func _sum(player: int, stat: String, tags: Array) -> Vector2i:
	var out := Vector2i.ZERO
	for line: String in levels[player]:
		var u: Dictionary = world.data.upgrades.get(line, {})
		var want: Array = u.get("affects_tags", [])
		if not want.is_empty() and not want.any(func(t) -> bool: return tags.has(t)):
			continue
		var ls: Array = u.get("levels", [])
		for i in mini(int(levels[player][line]), ls.size()):
			for f: Dictionary in ls[i].get("effects", []):
				if f.get("type") != "stat_mod" or f.get("stat") != stat:
					continue
				if f.has("mul"):
					out.x += roundi((float(f["mul"]) - 1.0) * 100.0)
				if f.has("add"):
					out.y += roundi(float(f["add"]) * 1000.0)
	return out


func hash_into(h) -> void:
	for p in levels.size():
		var keys := levels[p].keys()
		keys.sort()
		for k: String in keys:
			h.add_str(k)
			h.add_int(levels[p][k])
	var ids := active.keys()
	ids.sort()
	for bid: int in ids:
		h.add_int(bid)
		h.add_str(active[bid]["id"])
		h.add_int(active[bid]["left"])
