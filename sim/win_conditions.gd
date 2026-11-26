## Win and loss: evaluates the mode's win conditions (World.rules) once per
## tick, after deaths are removed, and ends the match on the World
## (game_over, winner, defeated, the "game_over" event).
##
## Elimination kinds knock a player out (player_defeated); the match ends
## when at most one player is left standing and someone was knocked out, so a
## World set up without buildings (tests, sandboxes) never ends by itself.
##   destroy_all_buildings  out once every building is gone (had at least one)
##   destroy_main_base      out once the first drop-off building (the hive,
##                          fixed on the first check) is destroyed
##   kill_hero              out on the first death of one of the player's heroes
##   eliminate_all          out once no units and no buildings are left
## Victory kinds end the match at once:
##   survive N minutes      every player still standing wins at that time
##   kill_units N           first player to kill N units of other players wins
##   hold_points            first player to hold `count` points (only its units
##                          inside) for `seconds` in a row wins
## time_limit_minutes: at the limit the standing player with the most kills
## wins; equal kills is a draw. The waves owner (sim/waves.gd) is never knocked
## out and never wins by surviving: it is the environment, not a contestant.
## All state is integer and hashed (replays and lockstep stay exact).
extends RefCounted

const Fixed = preload("fixed.gd")
const Entity = preload("entity.gd")
const GameData = preload("game_data.gd")
const StateHash = preload("state_hash.gd")

## Default control point radius (world units) and the map-centre fallback.
const DEFAULT_POINT_RADIUS := 6.0

## Weak: the World owns this object (see combat.gd).
var world:
	get:
		return _world_ref.get_ref()
var _world_ref: WeakRef

## Player -> kills of other players' units (kill_units, time limit).
var kills: Dictionary = {}
## Player -> main base entity id (destroy_main_base), fixed on first check.
var main_base: Dictionary = {}
## Player -> true once one of its heroes died (kill_hero).
var hero_lost: Dictionary = {}
## Player -> consecutive ticks holding enough points (hold_points).
var hold_ticks: Dictionary = {}
## Player -> owned something at some point (eliminate_all).
var _had_any: Dictionary = {}
## Players who won (several in co-op survival); empty on a draw.
var winners: Array[int] = []
## Ended by: the win condition kind, "time_limit" or "" while running.
var ended_by := ""


func _init(owner_world) -> void:
	_world_ref = weakref(owner_world)


## Players that can still win or lose (the waves owner sits out).
func contestants() -> Array[int]:
	var out: Array[int] = []
	for p in world.players.size():
		if not _exempt(p):
			out.append(p)
	return out


func _exempt(p: int) -> bool:
	return world.waves.enabled and world.waves.owner == p


## "victory", "defeat" or "draw" for `player` once the match is over ("" before).
func result_for(player: int) -> String:
	if not world.game_over:
		return ""
	if winners.is_empty():
		return "draw"
	return "victory" if winners.has(player) else "defeat"


func check() -> void:
	var w = world
	if w.game_over:
		return
	var rules = w.rules
	for c: Dictionary in rules.win_conditions:
		match str(c["kind"]):
			"destroy_all_buildings":
				_eliminate(func(p: int) -> bool:
					return w._building_count.get(p, 0) <= 0 and w._ever_had_building(p))
			"destroy_main_base":
				_fix_main_bases()
				_eliminate(func(p: int) -> bool:
					return main_base.has(p) and w.get_entity(int(main_base[p])) == null)
			"kill_hero":
				_eliminate(func(p: int) -> bool: return hero_lost.has(p))
			"eliminate_all":
				_eliminate(_wiped_out)
	if w.game_over:
		return
	var now: int = w.tick
	for c: Dictionary in rules.win_conditions:
		match str(c["kind"]):
			"survive":
				if now + 1 >= roundi(float(c.get("minutes", 0)) * 60.0 * Fixed.TICK_RATE):
					_end(_standing(), "survive")
					return
			"kill_units":
				for p in contestants():
					if not w.defeated.has(p) and int(kills.get(p, 0)) >= int(c.get("count", 1)):
						_end([p] as Array[int], "kill_units")
						return
			"hold_points":
				var p := _update_hold(c)
				if p >= 0:
					_end([p] as Array[int], "hold_points")
					return
	if not w.defeated.is_empty() and _alive().size() + (1 if w.waves.enabled else 0) <= 1:
		_end(_alive(), "elimination")
		return
	var limit: int = rules.time_limit_ticks()
	if limit > 0 and now + 1 >= limit:
		_end(_most_kills(_standing()), "time_limit")


## Marks every standing contestant for whom `out` is true as defeated.
func _eliminate(out: Callable) -> void:
	var w = world
	for p in contestants():
		if not w.defeated.has(p) and out.call(p):
			w.defeated.append(p)
			w._event("player_defeated", {"player": p})


## Standing contestants that are in the match (own or owned something;
## empty map slots are not).
func _standing() -> Array[int]:
	_note_owners()
	var out: Array[int] = []
	for p in contestants():
		if not world.defeated.has(p) and (_had_any.has(p) or world._ever_had_building(p)):
			out.append(p)
	return out


## Contestants still in the game: standing and ever had a building (or,
## with a unit-based elimination kind, anything). Empty map slots never
## count, so a 4-slot map with two sides ends like a 2-slot one. The waves
## owner is counted by the caller: it can still beat a knocked-out survivor.
func _alive() -> Array[int]:
	var w = world
	var by_units: bool = w.rules.has_win("kill_hero") or w.rules.has_win("eliminate_all")
	var out: Array[int] = []
	for p in _standing():
		if w._ever_had_building(p) or (by_units and _had_any.has(p)):
			out.append(p)
	return out


func _note_owners() -> void:
	if _had_any.size() >= world.players.size():
		return
	for e: Entity in world.entities():
		if e.alive and e.owner >= 0 and e.kind != Entity.Kind.RESOURCE:
			_had_any[e.owner] = true


func _end(win: Array[int], how: String) -> void:
	var w = world
	winners = win
	ended_by = how
	w.game_over = true
	# A wiped-out survival player loses to the waves owner.
	if winners.is_empty() and how == "elimination":
		for p in w.players.size():
			if _exempt(p):
				winners = [p] as Array[int]
	w.winner = winners[0] if winners.size() == 1 or (how == "survive" and not winners.is_empty()) else -1
	w._event("game_over", {"winner": w.winner, "winners": winners.duplicate(), "by": how})


func _most_kills(players: Array[int]) -> Array[int]:
	var best := -1
	var out: Array[int] = []
	for p in players:
		var k := int(kills.get(p, 0))
		if k > best:
			best = k
			out = [p] as Array[int]
		elif k == best:
			out.append(p)
	if out.size() != 1:
		out.clear()
	return out


## World._kill reports every death here (before the event list is cleared
## next tick): kills of other players' units, and hero deaths (kill_hero).
func on_died(t: Entity, killer_owner: int) -> void:
	if t.kind != Entity.Kind.UNIT or t.owner < 0:
		return
	if killer_owner >= 0 and killer_owner != t.owner:
		kills[killer_owner] = int(kills.get(killer_owner, 0)) + 1
	var ud: GameData.UnitDef = world.data.units.get(t.type_id)
	if ud != null and ud.has_tag(GameData.TAG_HERO):
		hero_lost[t.owner] = true


func _wiped_out(p: int) -> bool:
	var w = world
	var has := false
	for e: Entity in w.entities():
		if e.alive and e.owner == p and e.kind != Entity.Kind.RESOURCE:
			has = true
			break
	if has:
		_had_any[p] = true
		return false
	return _had_any.has(p)


## Each player's main base: its lowest-id drop-off building (else lowest-id
## building), fixed the first time the player owns one.
func _fix_main_bases() -> void:
	var w = world
	for p in w.players.size():
		if main_base.has(p):
			continue
		var any := -1
		for e: Entity in w.entities():
			if not e.alive or e.owner != p or e.kind != Entity.Kind.BUILDING:
				continue
			if w.data.buildings[e.type_id].is_dropoff():
				main_base[p] = e.id
				break
			if any < 0:
				any = e.id
		if not main_base.has(p) and any >= 0:
			main_base[p] = any


## Advances hold timers; returns the player who has held long enough, or -1.
func _update_hold(c: Dictionary) -> int:
	var w = world
	var pts := points_of(c)
	var need := clampi(int(c.get("count", pts.size())), 1, pts.size())
	var goal := maxi(1, roundi(float(c.get("seconds", 30)) * Fixed.TICK_RATE))
	var held := {}
	for pt: Dictionary in pts:
		var holder := holder_of(pt)
		if holder >= 0:
			held[holder] = int(held.get(holder, 0)) + 1
	var winner := -1
	for p in contestants():
		if w.defeated.has(p) or int(held.get(p, 0)) < need:
			hold_ticks.erase(p)
			continue
		hold_ticks[p] = int(hold_ticks.get(p, 0)) + 1
		if winner < 0 and int(hold_ticks[p]) >= goal:
			winner = p
	return winner


## Control points as {pos: Vector2i fixed, radius: int fixed}; the map centre
## (World.map_bounds) when the condition lists none.
func points_of(c: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var listed: Variant = c.get("points", [])
	if listed is Array and not (listed as Array).is_empty():
		for p: Dictionary in listed:
			out.append({"pos": Vector2i(Fixed.from_float(float(p["x"])), Fixed.from_float(float(p["y"]))),
				"radius": Fixed.from_float(float(p.get("radius", DEFAULT_POINT_RADIUS)))})
	else:
		var b: Rect2i = world.map_bounds
		var centre := b.position + b.size / 2 if b.size.x < 1_000_000_000 else Vector2i.ZERO
		out.append({"pos": centre, "radius": Fixed.from_float(DEFAULT_POINT_RADIUS)})
	return out


## The only player with live units on the point, or -1 (empty or contested).
func holder_of(pt: Dictionary) -> int:
	var holder := -1
	for e: Entity in world.entities():
		if not e.alive or e.kind != Entity.Kind.UNIT or e.owner < 0:
			continue
		if Fixed.dist(e.position, pt["pos"]) > int(pt["radius"]):
			continue
		if holder >= 0 and holder != e.owner:
			return -1
		holder = e.owner
	return holder


func hash_into(h: StateHash) -> void:
	for d: Dictionary in [kills, main_base, hold_ticks, _had_any, hero_lost]:
		var keys := d.keys()
		keys.sort()
		h.add_int(keys.size())
		for k: int in keys:
			h.add_int(k)
			h.add_int(int(d[k]))
	h.add_int(winners.size())
	for p in winners:
		h.add_int(p)
