## Fog of war and vision (sim/vision.gd, docs/FOG.md): stamping, explored
## memory, high ground, flyers, stealth and day/night sight. Sharing,
## targeting, ghosts and performance are in test_fog_2.gd.
extends "test_fog_base.gd"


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
