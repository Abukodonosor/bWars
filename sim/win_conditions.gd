## Win and loss for the match option "Win condition" (World.rules.win),
## checked once per tick after deaths are removed:
##   destroy_all_buildings  a player is out once every building is gone (the
##                          original rule); the last one standing wins
##   destroy_main_base      a player is out once its main base (the first
##                          drop-off building, fixed on the first check) dies
##   survive                every player still standing at the time wins;
##                          losing every building still knocks a player out
## A match only ends once someone was knocked out (or survive's time is up),
## so a World set up without buildings (tests, sandboxes) never ends by itself.
## Players that never had a building (empty map slots) do not count.
## Allied players (World.teams) win or lose together.
extends RefCounted

const Fixed = preload("fixed.gd")
const Entity = preload("entity.gd")
const StateHash = preload("state_hash.gd")
const Teams = preload("teams.gd")

## Weak: the World owns this object (see combat.gd).
var world:
	get:
		return _world_ref.get_ref()
var _world_ref: WeakRef

## Player -> main base entity id (destroy_main_base), fixed on first check.
var main_base: Dictionary = {}
## Players who won (several when survive ends the match); empty on a draw.
var winners: Array[int] = []


func _init(owner_world) -> void:
	_world_ref = weakref(owner_world)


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
	var kind: String = w.rules.win
	if kind == "destroy_main_base":
		_fix_main_bases()
		_eliminate(func(p: int) -> bool: return main_base.has(p) and w.get_entity(int(main_base[p])) == null)
	else:
		_eliminate(func(p: int) -> bool: return w._building_count.get(p, 0) <= 0 and w._ever_had_building(p))
	if kind == "survive" and w.tick + 1 >= w.rules.survive_minutes * 60 * Fixed.TICK_RATE:
		_end(_standing())
	elif not w.defeated.is_empty() and Teams.ids(w, _standing()).size() <= 1:
		# Teams (lobby alliances) share victory: every member of the last team
		# standing wins, knocked-out allies included. No teams = one each.
		_end(Teams.members(w, Teams.ids(w, _standing()), _took_part()))


func _eliminate(out: Callable) -> void:
	var w = world
	for p in w.players.size():
		if not w.defeated.has(p) and out.call(p):
			w.defeated.append(p)
			w._event("player_defeated", {"player": p})


## Players still in: had a building and not knocked out.
func _standing() -> Array[int]:
	var out: Array[int] = []
	for p in world.players.size():
		if not world.defeated.has(p) and world._ever_had_building(p):
			out.append(p)
	return out


## Players that ever had a building (in the match), knocked out or not.
func _took_part() -> Array[int]:
	var out: Array[int] = []
	for p in world.players.size():
		if world._ever_had_building(p):
			out.append(p)
	return out


func _end(win: Array[int]) -> void:
	var w = world
	winners = win
	w.game_over = true
	w.winner = winners[0] if winners.size() == 1 else -1
	w._event("game_over", {"winner": w.winner, "winners": winners.duplicate()})


## Each player's main base: its lowest-id drop-off building (else its
## lowest-id building), fixed the first time the player owns one.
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


func hash_into(h: StateHash) -> void:
	var keys := main_base.keys()
	keys.sort()
	for k: int in keys:
		h.add_int(k)
		h.add_int(int(main_base[k]))
	h.add_int(winners.size())
	for p in winners:
		h.add_int(p)
