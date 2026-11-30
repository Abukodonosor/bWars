## Win and loss for the match option "Win condition" (World.rules.win),
## checked once per tick after deaths are removed (docs/WIN_CONDITIONS.md):
##   base_loss_or_all_buildings  (default) a player is defeated when
##       (a) they have had no main base for rules.baseless_seconds (5 min) of
##           game time: the timer starts when their last main base dies and
##           stops and resets once a new one is finished (main_base.gd), or
##       (b) every building they own, sites included, is gone: at once.
##   base_loss_only          only (a)
##   destroy_all_buildings   only (b)
##   survive_n_minutes       (b); every player standing at survive_minutes wins
## Old names still work: destroy_main_base = base_loss_only, survive =
## survive_n_minutes. Units alone never keep a player alive. A defeated
## player's buildings are destroyed; their units stay.
## The timer only runs for a player who had a main base, and a match only
## ends once someone was knocked out (or time is up), so a World set up
## without buildings or halls (tests, sandboxes) never ends by itself.
## Allied players (World.teams) win or lose together: a team is out when all
## its players are.
extends RefCounted

const Fixed = preload("fixed.gd")
const Entity = preload("entity.gd")
const StateHash = preload("state_hash.gd")
const Teams = preload("teams.gd")
const MainBase = preload("main_base.gd")

## Ticks between main-base scans (the timer itself counts exact ticks).
const SCAN_EVERY := 4

## Weak: the World owns this object (see combat.gd).
var world:
	get:
		return _world_ref.get_ref()
var _world_ref: WeakRef

## Players who won (several when survive ends the match); empty on a draw.
var winners: Array[int] = []
## Players that ever had a counting main base.
var had_main: Dictionary = {}
## Player -> tick their last main base was lost (timer running).
var baseless_since: Dictionary = {}
## Player -> reason they were defeated ("baseless", "all_buildings_destroyed").
var reasons: Dictionary = {}
## Why the match ended ("" while it runs).
var end_reason := ""


func _init(owner_world) -> void:
	_world_ref = weakref(owner_world)


## "victory", "defeat" or "draw" for `player` once the match is over ("" before).
func result_for(player: int) -> String:
	if not world.game_over:
		return ""
	if winners.is_empty():
		return "draw"
	return "victory" if winners.has(player) else "defeat"


## Canonical kind for old option names.
static func kind_of(win: String) -> String:
	match win:
		"destroy_main_base":
			return "base_loss_only"
		"survive":
			return "survive_n_minutes"
	return win


## Game seconds left before `player` is defeated for having no main base
## (-1 when no timer runs). For the HUD warning.
func baseless_seconds_left(player: int) -> int:
	if not baseless_since.has(player):
		return -1
	var left: int = _limit() - (world.tick - int(baseless_since[player]))
	return maxi(0, (left + Fixed.TICK_RATE - 1) / Fixed.TICK_RATE)


func check() -> void:
	var w = world
	if w.game_over:
		return
	var kind := kind_of(w.rules.win)
	if kind in ["base_loss_or_all_buildings", "base_loss_only"]:
		_base_timer()
	if kind != "base_loss_only":
		for p in w.players.size():
			if not w.defeated.has(p) and w._building_count.get(p, 0) <= 0 and w._ever_had_building(p):
				_defeat(p, "all_buildings_destroyed")
	if kind == "survive_n_minutes" and w.tick + 1 >= w.rules.survive_minutes * 60 * Fixed.TICK_RATE:
		_end(_standing(), "time_up")
	elif not w.defeated.is_empty() and Teams.ids(w, _standing()).size() <= 1:
		# Teams (lobby alliances) share victory: every member of the last team
		# standing wins, knocked-out allies included. No teams = one each.
		_end(Teams.members(w, Teams.ids(w, _standing()), _took_part()), reasons.get(w.defeated[-1], ""))


func _limit() -> int:
	return world.rules.baseless_seconds * Fixed.TICK_RATE


func _base_timer() -> void:
	var w = world
	var t: int = w.tick
	if t % SCAN_EVERY == 0:
		var bases := MainBase.tally(w)
		for p in w.players.size():
			if w.defeated.has(p):
				continue
			if bases.has(p):
				had_main[p] = true
				if baseless_since.has(p):
					baseless_since.erase(p)
					w._event("baseless_cleared", {"player": p})
			elif had_main.has(p) and not baseless_since.has(p):
				baseless_since[p] = t
				w._event("baseless_started", {"player": p, "seconds_left": baseless_seconds_left(p)})
	var keys := baseless_since.keys()
	keys.sort()
	for p: int in keys:
		var elapsed: int = t - int(baseless_since[p])
		if elapsed >= _limit():
			baseless_since.erase(p)
			_defeat(p, "baseless")
		elif elapsed > 0 and elapsed % Fixed.TICK_RATE == 0:
			w._event("baseless_tick", {"player": p, "seconds_left": baseless_seconds_left(p)})


## Knocks `p` out: their buildings (sites included) are destroyed, units stay.
func _defeat(p: int, reason: String) -> void:
	var w = world
	w.defeated.append(p)
	reasons[p] = reason
	baseless_since.erase(p)
	w._event("player_defeated", {"player": p, "reason": reason})
	for e: Entity in w.entities():
		if e.alive and e.owner == p and e.kind == Entity.Kind.BUILDING:
			w._kill(e, -1)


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


func _end(win: Array[int], reason: String) -> void:
	var w = world
	winners = win
	end_reason = reason
	w.game_over = true
	w.winner = winners[0] if winners.size() == 1 else -1
	w._event("game_over", {"winner": w.winner, "winners": winners.duplicate()})
	w._event("match_over", {"winner": w.winner, "winners": winners.duplicate(), "reason": reason})


func hash_into(h: StateHash) -> void:
	for d: Dictionary in [had_main, baseless_since]:
		var keys := d.keys()
		keys.sort()
		h.add_int(keys.size())
		for k: int in keys:
			h.add_int(k)
			h.add_int(int(d[k]) if d[k] is int else 1)
	h.add_int(winners.size())
	for p in winners:
		h.add_int(p)
