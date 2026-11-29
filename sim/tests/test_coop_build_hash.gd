## Cooperative construction determinism: a busy crew scenario stays in sync,
## and the build slots feed the state hash.
extends "test_case.gd"

const H = preload("helpers.gd")
const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")
const World = preload("res://sim/world.gd")
const GameData = preload("res://sim/game_data.gd")

const SITE := Vector2(-6, -10)


func _workers(w: World, n: int) -> Array[int]:
	return H.ids_of(w, 0, "ant_worker").slice(0, n)


func _world_seeded(seed_value: int) -> World:
	var w := H.make_world(seed_value)
	H.rich(w, 0)
	var def: GameData.BuildingDef = w.data.buildings["ant_feeder"]
	def.workers_required = 2
	def.workers_max = 4
	def.build_speedup = 40
	for i in 3:
		w.spawn_unit("ant_worker", 0, H.at(-3 + i * 1.5, 6))
	w.issue(Command.train(0, 0, H.first_id(w, 0, "ant_hive"), "ant_worker"))
	return w


## Group build, a second site, a worker pulled off and sent to the other
## site, a late join, a death and a cancel, issued from the world's own state.
func _drive(w: World) -> void:
	var ids := _workers(w, 5)
	match w.tick:
		0:
			w.issue(Command.build_group(0, 0, ids.slice(0, 3), "ant_feeder", H.at(SITE.x, SITE.y)))
			w.issue(Command.build(0, 0, ids[3], "ant_feeder", H.at(-14, -10)))
		150:
			w.issue(Command.move(w.tick, 0, [ids[1]] as Array[int], H.at(4, 4)))
		220:
			var sites := H.ids_of(w, 0, "ant_feeder")
			w.issue(Command.join_build(w.tick, 0, [ids[4], ids[1]] as Array[int], sites[1]))
		300:
			w._kill(w.get_entity(ids[0]), -1)
		400:
			w.issue(Command.cancel_build(w.tick, 0, H.ids_of(w, 0, "ant_feeder")[0]))


func test_cooperative_build_is_deterministic() -> void:
	var a := _world_seeded(3)
	var b := _world_seeded(3)
	var seen := {}
	for i in 1500:
		_drive(a)
		_drive(b)
		a.step()
		b.step()
		for ev in a.events:
			seen[ev["type"]] = true
		if a.state_hash() != b.state_hash():
			check(false, "desync at tick %d" % a.tick)
			return
	for t in ["construction_started", "construction_worker_joined", "construction_worker_left",
			"construction_paused", "construction_resumed", "construction_progress", "construction_cancelled",
			"construction_finished"]:
		check(seen.has(t), "scenario exercised %s" % t)


func test_build_state_feeds_the_hash() -> void:
	var w := _world_seeded(1)
	w.issue(Command.build_group(0, 0, _workers(w, 2), "ant_feeder", H.at(SITE.x, SITE.y)))
	var site: Entity = null
	for i in 600:
		w.step()
		site = w.get_entity(H.first_id(w, 0, "ant_feeder"))
		if site != null and site.build_active >= 2:
			break
	check(site != null and site.build_active >= 2, "crew of 2 assembled")
	var h := w.state_hash()
	site.build_slots[0] = -1
	check(w.state_hash() != h, "slots are hashed")

