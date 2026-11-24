## Cooperative construction: crew minimum, speedup curve, build slots,
## leaving and dying builders, joining late, cancel refunds, shift-queues,
## and determinism.
extends "test_case.gd"

const H = preload("helpers.gd")
const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")
const World = preload("res://sim/world.gd")
const Fixed = preload("res://sim/fixed.gd")
const GameData = preload("res://sim/game_data.gd")
const Construction = preload("res://sim/construction.gd")
const DataLoader = preload("res://sim/data_loader.gd")

const SITE := Vector2(-6, -10)


## Player 0 base with plenty of money and `n` workers; the fixture feeder
## (30 s, 120 minerals) gets the given crew settings.
func _world(n: int, required: int, max_workers: int, speedup: int = 40) -> World:
	var w := H.make_world(1)
	H.rich(w, 0)
	var def: GameData.BuildingDef = w.data.buildings["ant_feeder"]
	def.workers_required = required
	def.workers_max = max_workers
	def.build_speedup = speedup
	var have := H.ids_of(w, 0, "ant_worker").size()
	for i in range(have, n):
		w.spawn_unit("ant_worker", 0, H.at(-3 + i * 1.5, 6))
	return w


func _workers(w: World, n: int) -> Array[int]:
	return H.ids_of(w, 0, "ant_worker").slice(0, n)


func _site(w: World) -> Entity:
	return w.get_entity(H.first_id(w, 0, "ant_feeder"))


func _run(w: World, n: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in n:
		w.step()
		out.append_array(w.events)
	return out


func _of(events: Array[Dictionary], type: String) -> Array[Dictionary]:
	return events.filter(func(e: Dictionary) -> bool: return e["type"] == type)


## Runs until every slot holder on the site has reached its slot.
func _until_crew(w: World, n: int, limit: int = 600) -> void:
	for i in limit:
		var s := _site(w)
		if s != null and s.build_active >= n:
			return
		w.step()
	check(false, "crew of %d never assembled" % n)


# --- Rate curve ---

func test_speedup_curve_has_diminishing_returns() -> void:
	var def := GameData.BuildingDef.new()
	def.workers_required = 2
	def.workers_max = 5
	def.build_speedup = 40
	var rates := []
	for n in 7:
		rates.append(def.build_rate_percent(n))
	# +40, +40/2, +40/3, then capped at workers_max.
	check_eq(rates, [0, 0, 100, 140, 160, 173, 173], "rate by crew size")


func test_crew_size_sets_progress_rate() -> void:
	for crew in [1, 2, 3]:
		var w := _world(3, 1, 3, 40)
		w.issue(Command.build_group(0, 0, _workers(w, crew), "ant_feeder", H.at(SITE.x, SITE.y)))
		_until_crew(w, crew)
		var before := _site(w).build_progress
		w.run(20)
		check_eq(_site(w).build_progress - before, 20 * [100, 140, 160][crew - 1], "crew %d progress per tick" % crew)


# --- Minimum crew ---

func test_construction_waits_for_the_required_crew() -> void:
	var w := _world(4, 2, 3)
	var ids := _workers(w, 2)
	w.issue(Command.build(0, 0, ids[0], "ant_feeder", H.at(SITE.x, SITE.y)))
	check(H.run_until_event(w, "construction_started") >= 0, "first worker lays the foundation")
	w.run(200)
	var site := _site(w)
	check_eq(site.build_progress, 0, "one of two workers: no progress")
	check(site.build_waiting, "waiting state exposed")
	check_eq(site.build_active, 1, "one on site")
	check_eq(site.hp, 50, "hp stays at the foundation value")
	w.issue(Command.join_build(w.tick, 0, [ids[1]] as Array[int], site.id))
	check(H.run_until_event(w, "construction_resumed") >= 0, "second worker starts it")
	w.run(10)
	check(site.build_progress > 0 and not site.build_waiting, "progressing")
	check(site.hp > 50, "hp grows with progress")


# --- Slots ---

func test_group_build_shares_one_site_and_spreads_out() -> void:
	var w := _world(3, 1, 3)
	var minerals: int = w.players[0]["minerals"]
	var ids := _workers(w, 3)
	var ev: Array[Dictionary] = []
	w.issue(Command.build_group(0, 0, ids, "ant_feeder", H.at(SITE.x, SITE.y)))
	for i in 300:
		w.step()
		ev.append_array(w.events)
		if _site(w) != null and _site(w).build_active == 3:
			break
	check_eq(H.ids_of(w, 0, "ant_feeder").size(), 1, "one site")
	check_eq(_of(ev, "construction_started").size(), 1, "one foundation")
	check_eq(w.players[0]["minerals"], minerals - 120, "paid once")
	var site := _site(w)
	var slots := {}
	for id in ids:
		var u := w.get_entity(id)
		check(u.build_slot >= 0 and u.build_joined, "worker %d building" % id)
		slots[u.build_slot] = true
		var at := Construction.slot_position(site, u.build_slot, u.radius)
		check(Fixed.dist(u.position, at) <= Construction.ARRIVE_TOLERANCE, "worker %d at its slot" % id)
	check_eq(slots.size(), 3, "three different slots")
	check_eq(_of(ev, "construction_worker_joined").size(), 3, "three joined events")


func test_full_site_turns_extra_workers_away() -> void:
	var w := _world(3, 1, 2)
	var ids := _workers(w, 3)
	w.issue(Command.build_group(0, 0, ids, "ant_feeder", H.at(SITE.x, SITE.y)))
	var ev := _run(w, 200)
	var rejected := _of(ev, "rejected")
	check_eq(rejected.size(), 1, "one turned away")
	check_eq(rejected[0]["reason"] if not rejected.is_empty() else "", "no room to build: site is full", "reason")
	var idle := ids.filter(func(id: int) -> bool: return w.get_entity(id).order == Entity.Order.IDLE)
	check_eq(idle.size(), 1, "exactly one goes idle")
	check_eq(_site(w).build_active, 2, "two build")


# --- Leaving ---

func test_worker_leaving_pauses_and_rejoining_resumes() -> void:
	var w := _world(2, 2, 2)
	var ids := _workers(w, 2)
	w.issue(Command.build_group(0, 0, ids, "ant_feeder", H.at(SITE.x, SITE.y)))
	_until_crew(w, 2)
	w.run(20)
	var site := _site(w)
	w.issue(Command.move(w.tick, 0, [ids[1]] as Array[int], H.at(5, 5)))
	var ev := _run(w, 2)
	var left := _of(ev, "construction_worker_left")
	check_eq(left.size(), 1, "left event")
	check_eq(left[0]["reason"] if not left.is_empty() else "", "reassigned", "reason")
	check_eq(_of(ev, "construction_paused").size(), 1, "paused event")
	var frozen := site.build_progress
	w.run(60)
	check_eq(site.build_progress, frozen, "no progress while short-handed")
	check_eq(site.build_slots.count(-1), 1, "slot freed")
	w.issue(Command.build_resume(w.tick, 0, ids[1], site.id))
	check(H.run_until_event(w, "construction_finished", 2000) >= 0, "finishes after rejoining")
	check_eq(site.hp, 500, "full hp")
	check_eq(w.get_entity(ids[0]).order, Entity.Order.IDLE, "crew idle afterwards")
	check_eq(w.get_entity(ids[0]).build_slot, -1, "slot cleared")


func test_worker_death_frees_the_slot_and_pauses() -> void:
	var w := _world(2, 2, 2)
	var ids := _workers(w, 2)
	w.issue(Command.build_group(0, 0, ids, "ant_feeder", H.at(SITE.x, SITE.y)))
	_until_crew(w, 2)
	var victim := w.get_entity(ids[0])
	w._kill(victim, -1)
	var ev := _run(w, 2)
	var left := _of(ev, "construction_worker_left")
	check_eq(left.size(), 1, "left event for the dead worker")
	check_eq(left[0]["reason"] if not left.is_empty() else "", "died", "reason")
	check(_site(w).build_waiting, "waiting for a replacement")
	check_eq(_site(w).build_slots.count(-1), 1, "slot freed")


# --- Joining late ---

func test_join_late_by_right_clicking_the_site() -> void:
	var w := _world(3, 1, 3, 40)
	var ids := _workers(w, 3)
	w.issue(Command.build(0, 0, ids[0], "ant_feeder", H.at(SITE.x, SITE.y)))
	_until_crew(w, 1)
	check_eq(_site(w).build_rate, 100, "alone: base rate")
	w.run(100)
	w.issue(Command.join_build(w.tick, 0, [ids[1], ids[2]] as Array[int], _site(w).id))
	_until_crew(w, 3)
	check_eq(_site(w).build_rate, 160, "three: +40 +20")


func test_group_members_join_a_site_laid_by_a_crewmate() -> void:
	# One worker starts far away, so the near one lays the site and the far
	# one joins it instead of failing placement on the overlap.
	var w := _world(2, 2, 2)
	var ids := _workers(w, 2)
	w.get_entity(ids[1]).position = H.at(20, 20)
	w.issue(Command.build_group(0, 0, ids, "ant_feeder", H.at(SITE.x, SITE.y)))
	# ~12 s walk for the far one, then 30 s of building.
	var ev := _run(w, 1200)
	check(_of(ev, "rejected").is_empty(), "no placement errors: %s" % [_of(ev, "rejected")])
	check_eq(_of(ev, "construction_finished").size(), 1, "built together")


# --- Cancel ---

func test_cancel_refunds_and_dismisses_the_crew() -> void:
	var w := _world(2, 1, 2)
	var ids := _workers(w, 2)
	w.data.buildings["ant_feeder"].cancel_refund = 75
	w.issue(Command.build_group(0, 0, ids, "ant_feeder", H.at(SITE.x, SITE.y)))
	_until_crew(w, 2)
	var minerals: int = w.players[0]["minerals"]
	var site := _site(w)
	w.issue(Command.cancel_build(w.tick, 0, site.id))
	w.step()
	var ev := _of(w.events, "construction_cancelled")
	check_eq(ev.size(), 1, "cancelled event")
	check_eq(ev[0]["refund"] if not ev.is_empty() else {}, {"minerals": 90}, "75% of 120")
	check_eq(w.players[0]["minerals"], minerals + 90, "refunded")
	check(w.get_entity(site.id) == null, "site removed")
	for id in ids:
		check_eq(w.get_entity(id).order, Entity.Order.IDLE, "builder %d idle" % id)
	check(not H.has_event(w, "died"), "a cancel is not a kill")


func test_cancel_rejects_finished_and_enemy_buildings() -> void:
	var w := _world(1, 1, 1)
	w.issue(Command.cancel_build(0, 0, H.first_id(w, 0, "ant_hive")))
	w.issue(Command.cancel_build(0, 0, H.first_id(w, 1, "ant_hive")))
	w.step()
	check_eq(_of(w.events, "rejected").size(), 2, "both rejected")
	check_eq(H.ids_of(w, 0, "ant_hive").size(), 1, "own hive still there")


# --- Queues ---

func test_shift_queued_builds_run_in_order() -> void:
	var w := _world(1, 1, 1)
	var id := _workers(w, 1)[0]
	w.issue(Command.build(0, 0, id, "ant_feeder", H.at(SITE.x, SITE.y)))
	w.issue(Command.build(0, 0, id, "ant_feeder", H.at(-14, -10), true))
	var ev := _run(w, 2 * 30 * Fixed.TICK_RATE + 600)
	var done := _of(ev, "construction_finished")
	check_eq(done.size(), 2, "both built")
	if done.size() == 2:
		check(w.get_entity(done[0]["id"]).position == H.at(SITE.x, SITE.y), "first order first")


func test_shift_queued_join_after_current_work() -> void:
	var w := _world(2, 2, 2)
	var ids := _workers(w, 2)
	w.issue(Command.build(0, 0, ids[0], "ant_feeder", H.at(SITE.x, SITE.y)))
	H.run_until_event(w, "construction_started")
	var site := _site(w)
	w.issue(Command.move(w.tick, 0, [ids[1]] as Array[int], H.at(0, 8)))
	w.issue(Command.join_build(w.tick, 0, [ids[1]] as Array[int], site.id, true))
	check(H.run_until_event(w, "construction_finished", 3000) >= 0, "queued join completes the crew")


# --- Determinism ---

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
	var w := _world(2, 2, 2)
	w.issue(Command.build_group(0, 0, _workers(w, 2), "ant_feeder", H.at(SITE.x, SITE.y)))
	_until_crew(w, 2)
	var h := w.state_hash()
	_site(w).build_slots[0] = -1
	check(w.state_hash() != h, "slots are hashed")


# --- Shipped data ---

func test_shipped_crews_follow_building_roles() -> void:
	var data := DataLoader.load_dir(DataLoader.default_data_dir())
	check(data.is_valid(), "loads: %s" % [data.errors])
	for b: GameData.BuildingDef in data.buildings.values():
		if b.build_ticks <= 0:
			continue
		check(b.workers_max >= b.workers_required, "%s max >= required" % b.id)
		if b.has_tag("townhall") or b.has_tag("upgrade"):
			check_eq(b.workers_required, 3, "%s needs 3" % b.id)
		elif b.has_tag("supply"):
			check_eq(b.workers_required, 1, "%s house needs 1" % b.id)
		elif b.id.ends_with("_feeder"):
			check(b.workers_required == 1 and b.workers_max == 2, "%s feeder 1-2" % b.id)
		elif not data.mutations_for_building(b.id).is_empty():
			check_eq(b.workers_required, 2, "%s mutation building needs 2" % b.id)
