## Fog of war and vision (sim/vision.gd, docs/FOG.md).
extends "test_case.gd"

const H = preload("helpers.gd")
const DataLoader = preload("res://sim/data_loader.gd")
const World = preload("res://sim/world.gd")
const Vision = preload("res://sim/vision.gd")
const Command = preload("res://sim/command.gd")
const MapData = preload("res://sim/map_data.gd")
const TerrainGrid = preload("res://sim/terrain_grid.gd")
const AbilityState = preload("res://sim/ability_state.gd")
const Fixed = preload("res://sim/fixed.gd")
const FOG_FIXTURES := "res://sim/tests/fixtures_fog"
const NightWorld = preload("fog_night_world.gd")


static func fog_data():
	var data = DataLoader.load_dirs([ProjectSettings.globalize_path(H.FIXTURES), ProjectSettings.globalize_path(FOG_FIXTURES)])
	assert(data.is_valid(), "fog fixtures invalid: %s" % [data.errors])
	return data


## Empty 2-player world with the shroud on.
static func fog_world(players := 2, settings := {}) -> World:
	var w := World.new(fog_data(), 1, players)
	var s := {"mode": "normal"}
	s.merge(settings, true)
	w.configure_fog(s)
	return w


static func cell_of(w: World, x: float, y: float) -> Vector2i:
	return Vector2i(int(x * Fixed.SCALE) / w.vision.cell, int(y * Fixed.SCALE) / w.vision.cell)


func test_off_by_default_sees_everything() -> void:
	var w := World.new(fog_data(), 1, 2)
	check(not w.fog_enabled, "a bare world has no shroud")
	var e := w.spawn_unit("ant_soldier", 1, H.at(100, 100))
	w.step()
	check(w.can_see(0, e), "fog off: everything visible")
	check_eq(w.visibility(0, Vector2i(3, 3)), Vision.VISIBLE, "fog off: every cell visible")


func test_vision_circle_stamping() -> void:
	var w := fog_world()
	w.spawn_unit("ant_soldier", 0, H.at(50, 50))
	w.step()
	# Sight 8 (default): cell centres within 8 world units of the unit's cell centre.
	check(w.is_visible(0, H.at(50, 50)), "own cell visible")
	check(w.is_visible(0, H.at(57, 50)), "7 units east visible")
	check(w.is_visible(0, H.at(50, 43)), "7 units north visible")
	check(not w.is_visible(0, H.at(60, 50)), "10 units east not visible")
	check(not w.is_visible(0, H.at(56, 56)), "diagonal corner (8.5) outside the circle")
	check(not w.is_visible(1, H.at(50, 50)), "the enemy does not share it")
	check_eq(w.visibility(0, cell_of(w, 80, 80)), Vision.UNEXPLORED, "far away unexplored")


func test_ref_counts_overlap_and_moves() -> void:
	var w := fog_world()
	var a := w.spawn_unit("ant_soldier", 0, H.at(50, 50))
	var b := w.spawn_unit("ant_soldier", 0, H.at(52, 50))
	w.step()
	a.alive = false
	w.step()
	check(w.is_visible(0, H.at(50, 50)), "the other unit still sees the overlap")
	b.alive = false
	w.step()
	check(not w.is_visible(0, H.at(50, 50)), "nobody left: fogged")
	check_eq(w.visibility(0, cell_of(w, 50, 50)), Vision.EXPLORED, "explored memory stays")


func test_explored_memory_follows_a_walk() -> void:
	var w := fog_world()
	var u := w.spawn_unit("ant_soldier", 0, H.at(20, 20))
	w.step()
	w.issue(Command.move(w.tick, 0, [u.id] as Array[int], H.at(60, 20)))
	w.run(400)
	check(Fixed.dist(u.position, H.at(60, 20)) < Fixed.SCALE * 2, "walked")
	check_eq(w.visibility(0, cell_of(w, 20, 20)), Vision.EXPLORED, "start is explored, not visible")
	check_eq(w.visibility(0, cell_of(w, 60, 20)), Vision.VISIBLE, "goal visible")
	check_eq(w.visibility(0, cell_of(w, 40, 50)), Vision.UNEXPLORED, "off the path unexplored")
	check(w.vision.explored_cells(0) > 0, "explored count kept")


func test_explored_mode_starts_explored() -> void:
	var w := fog_world(2, {"mode": "explored"})
	check(w.fog_enabled, "explored mode is a shroud")
	check_eq(w.visibility(0, Vector2i(60, 60)), Vision.EXPLORED, "whole map explored")
	w.spawn_unit("ant_soldier", 0, H.at(50, 50))
	w.step()
	check_eq(w.visibility(0, cell_of(w, 50, 50)), Vision.VISIBLE, "units still see")


## A 32x32-cell map with a plateau (level +2) in the east half.
static func plateau_world() -> World:
	var map = MapData.create(32, 32, "plateau")
	for y in 33:
		for x in range(16, 33):
			map.set_vertex_height(Vector2i(x, y), 20)
	var w := World.new(fog_data(), 1, 2)
	TerrainGrid.apply(w, map)
	w.configure_fog({"mode": "normal"})
	return w


func test_high_ground_blocks_sight_from_below() -> void:
	var w := plateau_world()
	check(not w.vision.levels.is_empty(), "heights give levels")
	# Low ground at x=28 (cell 14), the cliff edge is x=32 (cell 16). Sight 8.
	var low := w.spawn_unit("ant_soldier", 0, H.at(31, 30))
	var high := w.spawn_unit("ant_soldier", 1, H.at(35, 30))
	w.step()
	check(w.is_visible(0, H.at(25, 30)), "low unit sees low ground")
	check(not w.is_visible(0, H.at(35, 30)), "low unit cannot see up the cliff")
	check(not w.can_see(0, high), "unit on high ground hidden from below")
	check(w.can_see(1, low), "high ground sees down")
	check(w.is_visible(0, H.at(33, 30)), "the cells right next to a unit are always seen")


func test_flyers_see_over_cliffs_and_are_seen() -> void:
	var w := plateau_world()
	var flyer := w.spawn_unit("ant_flyer", 0, H.at(29, 30))
	var high := w.spawn_unit("ant_soldier", 1, H.at(35, 30))
	var enemy_flyer := w.spawn_unit("ant_flyer", 1, H.at(36, 34))
	var low := w.spawn_unit("ant_soldier", 0, H.at(29, 34))
	w.step()
	check(w.can_see(0, high), "flyers see onto the plateau")
	check(w.can_see(0, enemy_flyer), "enemy flyer visible")
	flyer.alive = false
	w.step()
	check(not w.can_see(0, high), "without the flyer the plateau is fogged")
	check(w.can_see(0, enemy_flyer), "a flyer over high ground is still seen from below (in range)")
	check(low.alive, "")


func test_stealth_and_detection() -> void:
	var w := fog_world()
	w.spawn_unit("ant_soldier", 0, H.at(50, 50))
	var sneak := w.spawn_unit("ant_soldier", 1, H.at(54, 50))
	sneak.ability_state = AbilityState.new()
	var buff := AbilityState.Buff.new()
	buff.type = "stealth"
	buff.key = "test#0"
	buff.ticks_left = 100000
	sneak.ability_state.buffs.append(buff)
	w.step()
	check(w.is_visible(0, sneak.position), "its cell is in sight")
	check(not w.can_see(0, sneak), "stealthed: invisible without detection")
	var watcher := w.spawn_unit("fog_watcher", 0, H.at(50, 52))
	w.step()
	check(w.can_see(0, sneak), "a detector in range reveals it")
	watcher.alive = false
	w.step()
	check(not w.can_see(0, sneak), "detector gone: hidden again")
	var reveal := AbilityState.Buff.new()
	reveal.type = "reveal"
	reveal.key = "test#1"
	reveal.ticks_left = 100000
	sneak.ability_state.buffs.append(reveal)
	check(w.can_see(0, sneak), "a reveal buff (abilities reveal effect) exposes it")


func test_burrowed_needs_a_detector_tower() -> void:
	var w := fog_world()
	w.spawn_unit("ant_soldier", 0, H.at(50, 50))
	var b := w.spawn_unit("ant_burrower", 1, H.at(53, 50))
	w.issue(Command.burrow(0, 1, [b.id] as Array[int], true))
	w.run(2)
	check(b.burrowed, "burrowed")
	check(not w.can_see(0, b), "burrowed units are hidden")
	w.spawn_building("fog_tower", 0, H.at(50, 56))
	w.step()
	check(w.can_see(0, b), "a detector tower reveals it")
	check(w.can_see(1, b), "always visible to its owner")


func test_day_night_vision_changes_the_circle() -> void:
	var w: World = NightWorld.new(fog_data(), 1, 2)
	w.configure_fog({"mode": "normal"})
	w.spawn_unit("ant_soldier", 0, H.at(50, 50))
	w.step()
	check(w.is_visible(0, H.at(57, 50)), "day sight 8")
	w.night = true
	# Sight radii are re-read within RADIUS_INTERVAL ticks.
	w.run(Vision.RADIUS_INTERVAL)
	check(not w.is_visible(0, H.at(57, 50)), "night sight 4: 7 units away is fogged")
	check(w.is_visible(0, H.at(53, 50)), "night sight still covers 3 units")
	w.night = false
	w.run(Vision.RADIUS_INTERVAL)
	check(w.is_visible(0, H.at(57, 50)), "day again")
	# The real clock, when this branch has it (feat/day-night).
	var real := World.new(fog_data(), 1, 2)
	if real.has_method("configure_day_night"):
		real.configure_fog({"mode": "normal"})
		var u := real.spawn_unit("ant_soldier", 0, H.at(50, 50))
		real.step()
		check_eq(real.vision.sight(u), real.vision_range(u), "fog uses the clock's sight")


func test_shared_vision_between_allies() -> void:
	var w := fog_world(3)
	w.vision.set_teams([0, 0, 1])
	w.spawn_unit("ant_soldier", 0, H.at(50, 50))
	var enemy := w.spawn_unit("ant_soldier", 2, H.at(54, 50))
	w.step()
	check(w.is_visible(1, H.at(50, 50)), "ally 1 sees through ally 0")
	check(w.can_see(1, enemy), "and sees the enemy there")
	check(not w.is_visible(2, H.at(50, 50)) or w.can_see(2, enemy), "enemy team keeps its own view")
	w.configure_fog({"mode": "normal", "shared_vision": false})
	w.step()
	check(not w.is_visible(1, H.at(50, 50)), "sharing off: ally 1 sees nothing")


func test_targeting_rejected_when_invisible() -> void:
	var w := fog_world()
	var u := w.spawn_unit("ant_soldier", 0, H.at(20, 20))
	var far := w.spawn_unit("ant_soldier", 1, H.at(60, 20))
	w.step()
	check(not w.can_see(0, far), "far enemy in fog")
	w.issue(Command.attack(w.tick, 0, [u.id] as Array[int], far.id))
	w.step()
	var rejected := false
	for ev in w.events:
		if ev["type"] == "rejected" and String(ev["reason"]) == "target is not visible":
			rejected = true
	check(rejected, "attack on a fogged target is rejected")
	check(u.order != u.Order.ATTACK, "no attack order")
	# Auto-acquire ignores enemies standing on unseen high ground.
	var pw := plateau_world()
	var low := pw.spawn_unit("ant_spitter", 0, H.at(29, 30))
	var high := pw.spawn_unit("ant_worker", 1, H.at(33.5, 30))
	pw.run(20)
	check(not pw.can_see(0, high) or Fixed.dist(low.position, high.position) < Fixed.SCALE * 4, "setup: hidden or adjacent")
	if not pw.can_see(0, high):
		check(low.attack_target != high.id, "no auto-acquire through the fog")


func test_attack_order_lost_in_fog_turns_to_attack_move() -> void:
	var w := fog_world()
	var u := w.spawn_unit("ant_soldier", 0, H.at(20, 20))
	var t := w.spawn_unit("ant_worker", 1, H.at(26, 20))
	w.step()
	w.issue(Command.attack(w.tick, 0, [u.id] as Array[int], t.id))
	w.step()
	check_eq(u.order, u.Order.ATTACK, "attacking a visible target")
	t.position = H.at(80, 20)
	w.step()
	w.step()
	check_eq(u.order, u.Order.ATTACK_MOVE, "lost target: attack-move to its last spot")


func test_fog_toggles_and_reveal_command() -> void:
	var w := fog_world()
	var far := w.spawn_unit("ant_soldier", 1, H.at(80, 80))
	w.spawn_unit("ant_soldier", 0, H.at(20, 20))
	w.step()
	check(not w.can_see(0, far), "fogged")
	w.issue(Command.set_fog(w.tick, 0, true))
	w.step()
	check(H.has_event(w, "rejected"), "reveal refused when the match does not allow it")
	check(not w.reveal_map, "still fogged")
	w.configure_fog({"mode": "normal", "allow_reveal": true})
	w.issue(Command.set_fog(w.tick, 0, true))
	w.step()
	check(w.reveal_map and H.has_event(w, "fog_changed"), "reveal applied")
	check(w.can_see(0, far), "map revealed")
	check_eq(w.visibility(0, Vector2i(60, 60)), Vision.VISIBLE, "every cell visible")
	w.issue(Command.set_fog(w.tick, 0, false))
	w.step()
	check(not w.can_see(0, far), "reveal off again")
	w.fog_enabled = false
	check(w.can_see(0, far), "shroud off")
	w.fog_enabled = true
	w.step()
	check(not w.can_see(0, far), "shroud back on")


func test_spotted_and_lost_events_and_ghosts() -> void:
	var w := fog_world()
	w.spawn_unit("ant_soldier", 0, H.at(20, 20))
	var hive := w.spawn_building("ant_hive", 1, H.at(26, 20))
	var spotted: Array[Dictionary] = []
	for i in 8:
		w.step()
		for ev in w.vision_events():
			if ev["type"] == "unit_spotted" and ev["player"] == 0:
				spotted.append(ev)
	check_eq(spotted.size(), 1, "spotted once")
	if not spotted.is_empty():
		check(spotted[0]["first"] and spotted[0]["id"] == hive.id, "first sighting of the hive")
	for e in w.entities():
		if e.owner == 0:
			e.position = H.at(90, 90)
	var lost := false
	for i in 8:
		w.step()
		for ev in w.vision_events():
			lost = lost or (ev["type"] == "unit_lost" and ev["id"] == hive.id)
	check(lost, "lost when out of sight")
	check(w.vision.ghosts(0).has(hive.id), "ghost remembered")
	check_eq(w.vision.ghosts(0)[hive.id]["type_id"], "ant_hive", "ghost keeps the last known type")
	hive.alive = false
	w.run(8)
	check(w.vision.ghosts(0).has(hive.id), "a dead building stays a ghost until its spot is seen again")
	for e in w.entities():
		if e.owner == 0:
			e.position = H.at(22, 20)
	w.run(8)
	check(not w.vision.ghosts(0).has(hive.id), "seen again: the ghost is gone")


func test_neutral_creeps_respect_fog() -> void:
	var w := plateau_world()
	var creep := w.spawn_unit("ant_spitter", -1, H.at(29, 30))
	var hidden := w.spawn_unit("ant_worker", 0, H.at(34, 30))
	w.run(40)
	check(not w.can_see(-1, hidden), "the creep cannot see up the cliff")
	check(creep.attack_target != hidden.id, "so it does not acquire")


func test_fog_is_deterministic_and_hashed() -> void:
	var hashes: Array[int] = []
	for run in 2:
		var w := fog_world()
		for i in 12:
			w.spawn_unit("ant_soldier", i % 2, H.at(20 + (i % 2) * 30, 10 + i * 4))
		var ids0 := H.ids_of(w, 0, "ant_soldier")
		w.issue(Command.attack_move(1, 0, ids0, H.at(60, 40)))
		w.run(300)
		hashes.append(w.state_hash())
	check_eq(hashes[0], hashes[1], "same run, same hash")
	var a := fog_world()
	var b := fog_world()
	a.spawn_unit("ant_soldier", 0, H.at(20, 20))
	b.spawn_unit("ant_soldier", 0, H.at(20, 20))
	a.step()
	b.step()
	check_eq(a.state_hash(), b.state_hash(), "identical")
	b.reveal_map = true
	check(a.state_hash() != b.state_hash(), "reveal changes the hash (it changes targeting)")


func test_performance_sanity_400_units() -> void:
	var w := fog_world()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 400:
		w.spawn_unit("ant_soldier", i % 2, H.at(rng.randf_range(5, 250), rng.randf_range(5, 250)))
	w.step()
	# Everyone moves one cell per tick (worst case), then cost per update.
	var t0 := Time.get_ticks_usec()
	for k in 20:
		for e in w.entities():
			e.position += Vector2i(w.vision.cell, 0) if k % 2 == 0 else Vector2i(-w.vision.cell, 0)
		w.vision.update()
	var per_tick := (Time.get_ticks_usec() - t0) / 20.0 / 1000.0
	print("    fog worst case (400 units all changing cell): %.2f ms per update" % per_tick)
	check(per_tick < 40.0, "fog update stays bounded (%.2f ms)" % per_tick)


## Delta shifts must leave exactly the counts a full re-stamp gives: walk
## units (some detectors, some flyers) around a hilly map, compare with a
## fresh world built from the final positions, then remove everyone: all
## counts must return to zero.
func test_incremental_shift_matches_full_rebuild() -> void:
	var w := plateau_world()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var types := ["ant_soldier", "fog_watcher", "ant_flyer"]
	for i in 30:
		w.spawn_unit(types[i % 3], i % 2, H.at(rng.randf_range(1, 63), rng.randf_range(1, 63)))
	w.vision.update(true)
	for k in 60:
		for e in w.entities():
			var step := Vector2i(rng.randi_range(-2, 2) * w.vision.cell, rng.randi_range(-2, 2) * w.vision.cell)
			e.position = Vector2i(clampi(e.position.x + step.x, 0, 63_000), clampi(e.position.y + step.y, 0, 63_000))
		w.vision.update()
	var fresh := plateau_world()
	for e in w.entities():
		fresh.spawn_unit(e.type_id, e.owner, e.position)
	fresh.vision.update(true)
	check(w.vision._vis == fresh.vision._vis, "visible counts match a full rebuild")
	check(w.vision._air == fresh.vision._air, "air counts match")
	check(w.vision._det == fresh.vision._det, "detection counts match")
	for e in w.entities():
		e.alive = false
	w.vision.update()
	var zero := true
	for v in w.vision._vis + w.vision._air + w.vision._det:
		if v != 0:
			zero = false
			break
	check(zero, "every count back to zero when all sources are gone")


## The demo base spans -60..60: the grid can start anywhere.
func test_grid_origin_for_maps_not_at_zero() -> void:
	var w := fog_world()
	w.vision.set_grid(60, 60, 2 * Fixed.SCALE, PackedInt32Array(), H.at(-60, -60))
	var u := w.spawn_unit("ant_soldier", 0, H.at(-30, -20))
	var far := w.spawn_unit("ant_soldier", 1, H.at(30, 20))
	w.step()
	check(w.is_visible(0, H.at(-27, -20)), "sees around a unit at negative coordinates")
	check(not w.is_visible(0, H.at(-10, -20)), "and not beyond its sight")
	check(not w.can_see(0, far), "enemy far away hidden")
	check_eq(w.visibility(0, Vector2i(15, 20)), Vision.VISIBLE, "cell (15,20) is world (-30,-20)")
	check(u.alive, "")
