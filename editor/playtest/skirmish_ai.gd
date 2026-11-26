## A small skirmish AI for test matches. It plays only through Commands, like
## a human or a network peer, so it never bends sim rules.
##
## Plan: keep every worker gathering (food and minerals balanced), mutate
## workers into fighters whenever it can afford it while keeping an economy,
## and send the army at the enemy start once it has a group. It uses only
## move, gather and mutate, so it works on any sim version; it does not
## build or micro. A placeholder until the game's AI (Agent F) lands; swap it
## out behind the same think() call.
extends RefCounted

const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")
const GameData = preload("res://sim/game_data.gd")
const Fixed = preload("res://sim/fixed.gd")

## Ticks between decisions (half a second): cheap, and reads as deliberate.
const THINK_EVERY := 10
## Workers kept gathering. Low because this AI does not train workers.
const MIN_WORKERS := 2
const ATTACK_GROUP := 4

var world
var player := 1
var target := Vector2i.ZERO
## Short log of decisions for the HUD.
var last_action := "Starting up"
var _attacking: Dictionary = {}


func _init(w, p: int, enemy_start: Vector2i) -> void:
	world = w
	player = p
	target = enemy_start


func think() -> void:
	if world.tick % THINK_EVERY != player:
		return
	var workers: Array = []
	var fighters: Array = []
	var buildings: Array = []
	for e in world.entities():
		if not e.alive or e.owner != player or e.hidden:
			continue
		if e.kind == Entity.Kind.BUILDING:
			buildings.append(e)
		elif e.kind == Entity.Kind.UNIT and not e.mutating:
			if world.data.units[e.type_id].has_tag(GameData.TAG_WORKER):
				workers.append(e)
			else:
				fighters.append(e)
	_gather(workers)
	_mutate(workers, buildings)
	_attack(fighters)


func _gather(workers: Array) -> void:
	var res: Dictionary = world.players[player]
	var want := "food" if int(res.get("food", 0)) <= int(res.get("minerals", 0)) else "minerals"
	for w in workers:
		if w.order != Entity.Order.IDLE:
			continue
		var def: GameData.UnitDef = world.data.units[w.type_id]
		var node = _nearest_node(w.position, want, def)
		if node == null:
			node = _nearest_node(w.position, "minerals" if want == "food" else "food", def)
		if node != null:
			var ids: Array[int] = [w.id]
			world.issue(Command.gather(world.tick, player, ids, node.id))
			last_action = "Worker %d gathers %s" % [w.id, node.resource_kind]
			want = "minerals" if want == "food" else "food"


func _nearest_node(from: Vector2i, kind: String, def: GameData.UnitDef):
	var best = null
	var best_d := 0
	for e in world.entities():
		if e.alive and e.kind == Entity.Kind.RESOURCE and e.resource_kind == kind and def.can_gather(kind):
			var d := Fixed.dist(from, e.position)
			if best == null or d < best_d:
				best = e
				best_d = d
	return best


func _mutate(workers: Array, buildings: Array) -> void:
	if workers.size() <= MIN_WORKERS:
		return
	# One worker on its way at a time: re-ordering it every think (with the
	# rotating pick below) would keep turning it around before it arrives.
	for w in workers:
		if w.order == Entity.Order.MUTATE:
			return
	var res: Dictionary = world.players[player]
	var options: Array = []
	for b in buildings:
		for m: GameData.MutationDef in world.data.mutations_for_building(b.type_id):
			var affordable := true
			for k: String in m.cost:
				if int(res.get(k, 0)) < m.cost[k]:
					affordable = false
			if affordable:
				options.append([b, m])
	if options.is_empty():
		return
	# Rotate through what is affordable so the army is mixed.
	var pick: Array = options[(world.tick / THINK_EVERY) % options.size()]
	var b = pick[0]
	var m: GameData.MutationDef = pick[1]
	for w in workers:
		if w.type_id == m.from_unit and w.carry_amount == 0:
			world.issue(Command.mutate(world.tick, player, w.id, b.id, m.id))
			last_action = "Mutating a worker into %s" % m.to_unit
			return


func _attack(fighters: Array) -> void:
	var idle: Array[int] = []
	for f in fighters:
		if f.order == Entity.Order.IDLE and not _attacking.has(f.id):
			idle.append(f.id)
	if idle.size() >= ATTACK_GROUP:
		world.issue(Command.move(world.tick, player, idle, target))
		for id in idle:
			_attacking[id] = true
		last_action = "Sending %d fighters at the enemy base" % idle.size()
