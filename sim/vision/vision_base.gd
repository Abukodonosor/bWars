## Vision layer 0 (base of the chain ending in sim/vision.gd): constants,
## state, grid allocation, alliances and vision sources.
extends RefCounted


const Fixed = preload("res://sim/fixed.gd")
const Entity = preload("res://sim/entity.gd")

enum { UNEXPLORED, EXPLORED, VISIBLE }
## Shroud modes (match setting "Fog of war").
const MODES: Array[String] = ["normal", "explored", "off"]

## Default vision cell (one map cell) and the grid used before a map sets one.
const DEFAULT_CELL := 2 * Fixed.SCALE
const DEFAULT_GRID := 128
## A height level per this much ground height (world units). Slopes inside
## one level never block sight; a step up of a level does.
const LEVEL_HEIGHT := 1.0
## Level given to terrain with "blocks_vision" (rock walls): no ground source
## stands that high, so walls are never seen except from right next to them.
## Sight still passes over them: there is no line-of-sight ray cast (docs/MAPS.md).
const WALL_LEVEL := 1 << 20
## Visibility events (unit_spotted / unit_lost) are checked for each entity
## once per EVENT_INTERVAL ticks, a slice of entities (by id) per tick.
const EVENT_INTERVAL := 10
## Sight and detection radii of unmoved sources are re-read once per this
## many ticks (staggered by id): day/night changes land within half a second.
const RADIUS_INTERVAL := 10
## Moves of at most this many cells per axis update the stamp by difference.
const MAX_SHIFT := 2

# Stamp record layout (PackedInt32Array per source id).
const S_SLOT := 0
const S_CX := 1
const S_CY := 2
const S_R := 3
const S_LEVEL := 4
const S_DET := 5
const S_AIR := 6
const S_LEN := 7

var world
## Shroud on. Off: everything is visible and nothing is tracked.
var enabled := false
## Everything visible (sandbox / vs-bot reveal). Stealth still needs detection.
var reveal_map := false
## Whether the reveal command is allowed this match (vs bot, sandbox).
var allow_reveal := false
## Allies (same team) share their vision.
var shared_vision := true
## The match setting the shroud started from ("normal", "explored", "off").
var mode := "off"

var cell := DEFAULT_CELL
## World position (fixed) of the grid's top-left corner (maps start at 0,0).
var origin := Vector2i.ZERO
var w := DEFAULT_GRID
var h := DEFAULT_GRID
## Height level per cell (empty = flat map).
var levels := PackedInt32Array()

## Per slot (owner + 1; slot 0 = neutral): counts and memory.
## Flat arrays indexed slot * _n + cell, so writes happen in place (a packed
## array inside an Array would be copied on write).
var _n := DEFAULT_GRID * DEFAULT_GRID
var _slots := 1
var _vis := PackedInt32Array()
var _air := PackedInt32Array()
var _det := PackedInt32Array()
var _explored := PackedByteArray()
var _explored_count := PackedInt32Array()
## Slot -> slots whose vision it uses (itself plus vision-sharing allies).
var _view_slots: Array[PackedInt32Array] = []
## Source id -> stamp record.
var _stamps: Dictionary = {}
## Radius (fixed) -> half widths per row, cached circle shapes.
var _spans: Dictionary = {}
## Per player: entity ids ever seen (for the "first" flag on unit_spotted).
var _ever_seen: Array[Dictionary] = []
## Per player: building id -> last known state while fogged (ghosts).
var _ghosts: Array[Dictionary] = []
var _has_vision_range := false
## Wall time spent in update() and how many updates ran (benchmarks).
var cost_usec := 0
## Bumped whenever a count grid changes (client: rebuild the fog texture only
## when something changed). Not state.
var version := 0
var updates := 0
## Scratch list of candidate columns for _shift.
var _cand := PackedInt32Array()


func _allocate() -> void:
	_slots = world.players.size() + 1
	_n = w * h
	_vis = PackedInt32Array()
	_vis.resize(_slots * _n)
	_air = PackedInt32Array()
	_air.resize(_slots * _n)
	_det = PackedInt32Array()
	_det.resize(_slots * _n)
	_explored = PackedByteArray()
	_explored.resize(_slots * _n)
	_ever_seen.clear()
	_ghosts.clear()
	_explored_count.resize(_slots)
	_explored_count.fill(0)
	for p in world.players.size():
		_ever_seen.append({})
		_ghosts.append({})
	_stamps.clear()
	for e: Entity in world._entities:
		e.vision_rec = PackedInt32Array()
		e.vision_pos = Vector2i(-1, -1)
		e.vision_seen = 0
	_rebuild_view_slots()


func _rebuild_view_slots() -> void:
	_view_slots.clear()
	var n: int = world.players.size()
	_view_slots.append(PackedInt32Array([0]))
	for p in n:
		var slots := PackedInt32Array([p + 1])
		if shared_vision:
			for q in n:
				if q != p and allied(p, q):
					slots.append(q + 1)
		_view_slots.append(slots)


## Same team (players only; neutral creeps have no allies).
func allied(a: int, b: int) -> bool:
	if a == b:
		return true
	if a < 0 or b < 0:
		return false
	var t: Array = world.teams
	if a >= t.size() or b >= t.size():
		return false
	return t[a] == t[b]


# --- Sources ---

## Vision radius (fixed-point) of a source right now: unit sight (changed by
## day and night when the clock exists), building sight, 0 for resources.
func sight(e: Entity) -> int:
	if e.kind == Entity.Kind.UNIT:
		if _has_vision_range:
			return world.vision_range(e)
		var ud = world.data.units.get(e.type_id)
		return ud.acquire_range if ud != null else 0
	if e.kind == Entity.Kind.BUILDING:
		var bd = world.data.buildings.get(e.type_id)
		if bd == null:
			return 0
		var r: int = bd.sight
		if bd.weapon != null:
			r = maxi(r, bd.weapon.acquire_range)
		return r
	return 0


## Detection radius (fixed-point): reveals stealthed and burrowed enemies.
func detection(e: Entity) -> int:
	if e.kind == Entity.Kind.UNIT:
		var ud = world.data.units.get(e.type_id)
		return ud.detection if ud != null else 0
	if e.kind == Entity.Kind.BUILDING and not e.constructing:
		var bd = world.data.buildings.get(e.type_id)
		return bd.detection if bd != null else 0
	return 0


static func stealthed(e: Entity) -> bool:
	if e.burrowed:
		return true
	return e.ability_state != null and e.ability_state.has_buff_type("stealth")


static func revealed(e: Entity) -> bool:
	return e.ability_state != null and e.ability_state.has_buff_type("reveal")
