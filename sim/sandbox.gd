## Sandbox (Demo / Sandbox mode): the debug command set and the cheats it
## switches on, plus snapshots of the arena as a replayable command log.
##
## Only active on a World created with sandbox = true. There every
## Command.debug_* is applied here; on any other World they are rejected and
## none of the hooks below run, so normal matches, replays and their state
## hashes are untouched. Everything is still deterministic: debug commands
## are ordinary queued Commands, cheats act inside World.step in id order,
## and their switches are part of the state hash.
##
## Snapshots are the command log, not a memory dump: restoring rebuilds the
## same start (same map, seed, setup) and replays every logged command at the
## tick it was issued. The sim is deterministic, so that lands on exactly the
## saved state (the saved hash is checked), and new sim fields can never be
## forgotten by a serialiser.
extends RefCounted

const Entity = preload("entity.gd")
const GameData = preload("game_data.gd")
const Command = preload("command.gd")
const SandboxOps = preload("sandbox_ops.gd")

const SNAPSHOT_FORMAT := 1
## What "unlimited resources" tops every resource up to.
const UNLIMITED_AMOUNT := 99_999
## Upper bounds on external input: spawn count per command, resources per command.
const MAX_SPAWN := 50
const MAX_RESOURCES := 1_000_000
const ALL_OWNERS := -999

## Weak: the World owns this object (see combat.gd).
var world:
	get:
		return _world_ref.get_ref()
var _world_ref: WeakRef

var instant_build := false
var instant_mutation := false
## Player index -> true.
var unlimited := {}
var passive := {}
## Entity id -> true: cannot die.
var god := {}
## Every command issued to the World, in issue order: {"at": world tick when
## issued, "cmd": Command.to_dict()}.
var command_log: Array[Dictionary] = []


func _init(owner_world) -> void:
	_world_ref = weakref(owner_world)


func record(cmd: Command, at: int) -> void:
	command_log.append({"at": at, "cmd": cmd.to_dict()})


func is_god(e: Entity) -> bool:
	return god.has(e.id)


func is_passive(owner: int) -> bool:
	return passive.has(owner)


# --- Commands ---

func apply(cmd: Command) -> void:
	var w = world
	match cmd.debug_op:
		"spawn":
			_spawn(cmd)
		"resources":
			if not _valid_player(cmd.target_id):
				w._reject(cmd, "no such player")
				return
			var amount := clampi(cmd.amount, -MAX_RESOURCES, MAX_RESOURCES)
			var add := {}
			for r: String in w.RESOURCES:
				add[r] = maxi(amount, -int(w.players[cmd.target_id].get(r, 0)))
			w.add_resources(cmd.target_id, add)
		"unlimited":
			if not _valid_player(cmd.target_id):
				w._reject(cmd, "no such player")
				return
			_set_flag(unlimited, cmd.target_id, cmd.amount != 0)
		"passive":
			if not _valid_player(cmd.target_id):
				w._reject(cmd, "no such player")
				return
			_set_flag(passive, cmd.target_id, cmd.amount != 0)
			if cmd.amount != 0:
				# Dummies stop fighting at once, not after their current swing.
				for e: Entity in w.entities():
					if e.alive and e.owner == cmd.target_id:
						e.attack_target = -1
						e.windup_timer = 0
						e.windup_target = -1
		"instant_build":
			instant_build = cmd.amount != 0
		"instant_mutation":
			instant_mutation = cmd.amount != 0
		"hero_level":
			_hero_level(cmd)
		"skill_points":
			var e: Entity = w.get_entity(cmd.target_id)
			var r = w.heroes.record_of(e)
			if r == null:
				w._reject(cmd, "not a hero")
				return
			r.points = clampi(r.points + cmd.amount, 0, 99)
		"heal_all":
			for e: Entity in w.entities():
				if e.alive and e.kind != Entity.Kind.RESOURCE and not e.constructing \
						and (cmd.target_id == ALL_OWNERS or e.owner == cmd.target_id):
					e.hp = w.max_hp(e)
					if e.ability_state != null:
						e.ability_state.mana_milli = w.abilities.max_mana(e) * 1000
		"set_hp":
			for e: Entity in _targets(cmd):
				e.hp = clampi(w.max_hp(e) * cmd.amount / 100, 1, w.max_hp(e))
		"kill":
			for e: Entity in _targets(cmd):
				god.erase(e.id)
				w._kill(e, -1)
		"remove":
			for e: Entity in _targets(cmd):
				remove(e)
		"clear_enemy":
			for e: Entity in w.entities():
				if e.alive and e.kind != Entity.Kind.RESOURCE and e.owner >= 0 and e.owner != cmd.player:
					remove(e)
		"god":
			for e: Entity in _targets(cmd):
				_set_flag(god, e.id, cmd.amount != 0)
		_:
			if not SandboxOps.apply(w, cmd):
				w._reject(cmd, "unknown debug command '%s'" % cmd.debug_op)


## Live units and buildings named by the command (any owner: it is a sandbox).
func _targets(cmd: Command) -> Array[Entity]:
	var out: Array[Entity] = []
	for id in cmd.unit_ids:
		var e: Entity = world.get_entity(id)
		if e != null and e.kind != Entity.Kind.RESOURCE:
			out.append(e)
	return out


func _valid_player(p: int) -> bool:
	return p >= 0 and p < world.players.size()


static func _set_flag(flags: Dictionary, key: int, on: bool) -> void:
	if on:
		flags[key] = true
	else:
		flags.erase(key)


func _spawn(cmd: Command) -> void:
	var w = world
	if cmd.target_id < -1 or cmd.target_id >= w.players.size():
		w._reject(cmd, "no such owner")
		return
	var ids: Array[int] = []
	if w.data.units.has(cmd.type_id):
		for k in clampi(cmd.amount, 1, MAX_SPAWN):
			ids.append(w.spawn_unit(cmd.type_id, cmd.target_id, w.free_spot_for(cmd.type_id, cmd.target_pos)).id)
	elif w.data.buildings.has(cmd.type_id):
		var reason: String = w.placement_error(cmd.type_id, cmd.target_pos)
		if not reason.is_empty():
			w._reject(cmd, reason)
			return
		ids.append(w.spawn_building(cmd.type_id, cmd.target_id, cmd.target_pos).id)
	else:
		w._reject(cmd, "unknown unit or building '%s'" % cmd.type_id)
		return
	w._event("debug_spawned", {"ids": ids, "type_id": cmd.type_id, "owner": cmd.target_id, "player": cmd.player})


func _hero_level(cmd: Command) -> void:
	var w = world
	var e: Entity = w.get_entity(cmd.target_id)
	var r = w.heroes.record_of(e)
	if r == null:
		w._reject(cmd, "not a hero")
		return
	var h: GameData.HeroDef = w.heroes.def_of(r)
	var level := clampi(cmd.amount, 1, h.max_level)
	if level < r.level:
		w._reject(cmd, "a hero's level can only be raised (spawn a new one to start over)")
		return
	if level > r.level:
		w.heroes.add_xp(e, h.xp_for_level(level) - r.xp)


## Takes an entity out without a death: no "died" event, bounty, XP or death
## passives. A removed hero counts as dead (it can be revived at an altar).
func remove(e: Entity) -> void:
	var w = world
	god.erase(e.id)
	var r = w.heroes.record_of(e)
	if r != null:
		r.dead = true
		r.entity_id = -1
	if e.kind == Entity.Kind.BUILDING and w._is_entrance(e):
		var partner: Entity = w.get_entity(e.linked_to)
		if partner != null:
			partner.linked_to = -1
			partner.tunnel_id = -1
	e.alive = false
	w._event("removed", {"id": e.id, "type_id": e.type_id, "kind": e.kind, "owner": e.owner})


# --- Per-tick cheats (World.step, after commands) ---

func tick() -> void:
	var w = world
	var owners := unlimited.keys()
	owners.sort()
	for p: int in owners:
		for r: String in w.RESOURCES:
			w.players[p][r] = maxi(int(w.players[p].get(r, 0)), UNLIMITED_AMOUNT)
	if not instant_build and not instant_mutation:
		return
	for e: Entity in w.entities():
		if not e.alive:
			continue
		if instant_mutation and e.mutating and e.timer > 1:
			e.timer = 1
		if not instant_build or e.kind != Entity.Kind.BUILDING:
			continue
		if e.constructing:
			e.build_progress = e.build_total
			w.construction._finish(e)
		elif not e.production.is_empty():
			var ud: GameData.UnitDef = w.data.units[e.production[0]]
			e.production_timer = maxi(e.production_timer, ud.build_ticks - 1)
	if instant_build:
		for r in w.heroes.records:
			if r.dead and r.altar_id >= 0:
				r.revive_left = mini(r.revive_left, 1)


## Called from World._kill: a god unit survives at full HP instead.
func spare(e: Entity) -> bool:
	if not god.has(e.id):
		return false
	e.hp = world.max_hp(e)
	return true


func hash_into(h) -> void:
	h.add_int(1 if instant_build else 0)
	h.add_int(1 if instant_mutation else 0)
	for flags: Dictionary in [unlimited, passive, god]:
		var keys := flags.keys()
		keys.sort()
		h.add_int(keys.size())
		for k: int in keys:
			h.add_int(k)


# --- Snapshots ---

## The arena as a replayable log. `setup` is whatever the caller needs to
## rebuild the same start (map, sides, seed); it is stored as is.
func snapshot(setup: Dictionary = {}) -> Dictionary:
	var w = world
	return {"format": SNAPSHOT_FORMAT, "tick": w.tick, "hash": w.state_hash(), "setup": setup.duplicate(true),
		"log": command_log.duplicate(true)}


## Replays `snap` into a freshly set up sandbox World (tick 0, built the same
## way as the saved one). Returns "" or why it failed. A hash mismatch means
## the start was not the same (different map, data or code).
static func restore(w, snap: Dictionary) -> String:
	if int(snap.get("format", 0)) != SNAPSHOT_FORMAT:
		return "unsupported snapshot format"
	if not w.sandbox or w.tick != 0:
		return "restore needs a fresh sandbox world"
	var target := int(snap.get("tick", 0))
	var entries: Array = snap.get("log", [])
	var i := 0
	while true:
		while i < entries.size() and int(entries[i]["at"]) <= w.tick:
			var c = Command.from_dict(entries[i]["cmd"])
			if c == null:
				return "unknown command in snapshot: %s" % entries[i]["cmd"]
			w.issue(c)
			i += 1
		if w.tick >= target:
			break
		w.step()
	if snap.has("hash") and int(snap["hash"]) != w.state_hash():
		return "replay diverged (state hash %d, saved %d)" % [w.state_hash(), int(snap["hash"])]
	return ""
