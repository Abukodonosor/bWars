## Creep camps (aggro, leash, sleep, respawn), bounties, drops and mercenary
## camps on the real neutral data (sim/neutral.gd, docs/NEUTRALS.md).
extends "test_case.gd"

const H = preload("helpers.gd")
const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Command = preload("res://sim/command.gd")
const DataLoader = preload("res://sim/data_loader.gd")
const Fixed = preload("res://sim/fixed.gd")
const Neutral = preload("res://sim/neutral.gd")
const MapData = preload("res://sim/map_data.gd")
const MapSetup = preload("res://sim/map_setup.gd")

const CAMP := 100
const TPS := Fixed.TICK_RATE

static var _data = null


## Real data, loaded once (the tests never edit it except where noted).
static func _real():
	if _data == null:
		_data = DataLoader.load_dir(DataLoader.default_data_dir())
		assert(_data.is_valid(), "data invalid: %s" % [_data.errors])
	return _data


func _world(seed_value: int = 1) -> World:
	var w := World.new(_real(), seed_value, 2)
	H.rich(w, 0)
	H.rich(w, 1)
	return w


## A camp at (20, 20) with the given creeps in a small ring.
func _camp(w: World, units: Array, extra: Dictionary = {}) -> Array[Entity]:
	var c := {"id": CAMP, "name": "Test camp", "x": 20.0, "y": 20.0, "guard_radius": 6.0, "difficulty": "easy",
		"hero_level": 1}
	c.merge(extra, true)
	w.neutral.add_camp(c)
	var out: Array[Entity] = []
	for i in units.size():
		var e := w.spawn_unit(units[i], -1, H.at(20.0 + 1.5 * i, 20.0))
		w.neutral.add_creep(e, CAMP)
		out.append(e)
	return out


func _ids(arr: Array) -> Array[int]:
	var out: Array[int] = []
	for e: Entity in arr:
		out.append(e.id)
	return out


func _saw(w: World, type: String, ticks: int) -> Dictionary:
	return H.step_until(w, type, ticks)


func test_neutral_data_loads() -> void:
	var d = _real()
	var sizes := {}
	for u: Variant in d.units.values():
		if not u.creep_size.is_empty():
			sizes[u.creep_size] = int(sizes.get(u.creep_size, 0)) + 1
	for s in ["tiny", "small", "medium", "large", "huge"]:
		check(int(sizes.get(s, 0)) >= 3, "at least three %s creeps: %s" % [s, sizes])
	check_eq(d.units["creep_rhino_ancient"].level, 10, "boss level")
	check_eq(d.units["creep_aphid"].sleeps_at, "night", "aphids sleep at night")
	check(d.units["creep_wasp"].creep_bounty.get("food", 0) > 0, "bounty loaded")
	check(d.buildings["neutral_wasp_merc_nest"].is_mercenary(), "merc camp loaded")


func test_idle_camp_ignores_units_outside_guard_radius() -> void:
	var w := _world()
	var creeps := _camp(w, ["creep_aphid", "creep_aphid"])
	var scout := w.spawn_unit("ant_worker", 0, H.at(30, 20))
	w.run(40)
	check_eq(w.neutral.creep_state(creeps[0]), Neutral.State.IDLE, "calm while the scout stays 10 away")
	check_eq(creeps[0].position, H.at(20, 20), "creep stays home")
	check(scout.hp == w.max_hp(scout), "scout untouched")


func test_entering_guard_radius_aggroes_the_whole_camp() -> void:
	var w := _world()
	var creeps := _camp(w, ["creep_aphid", "creep_aphid", "creep_ladybug"])
	var scout := w.spawn_unit("ant_worker", 0, H.at(32, 20))
	w.issue(Command.move(0, 0, _ids([scout]), H.at(24, 20)))
	var ev := _saw(w, "camp_aggro", 200)
	check_eq(ev.get("camp"), CAMP, "camp aggroes")
	check_eq(ev.get("target"), scout.id, "on the intruder")
	for c in creeps:
		check_eq(w.neutral.creep_state(c), Neutral.State.FIGHT, "every member fights (group aggro)")


func test_hitting_one_creep_pulls_its_camp_and_linked_camps() -> void:
	var w := _world()
	var creeps := _camp(w, ["creep_aphid", "creep_aphid"], {"guard_radius": 3.0})
	w.neutral.add_camp({"id": 101, "x": 26.0, "y": 20.0, "guard_radius": 3.0})
	var neighbour := w.spawn_unit("creep_gnat", -1, H.at(26, 20))
	w.neutral.add_creep(neighbour, 101)
	# A ranged ant well outside both guard radii shoots one aphid.
	var shooter := w.spawn_unit("ant_spitter", 0, H.at(20, 15))
	shooter.speed = 0
	w.issue(Command.attack(0, 0, _ids([shooter]), creeps[0].id))
	_saw(w, "damaged", 200)
	w.run(2)
	check_eq(w.neutral.creep_state(creeps[1]), Neutral.State.FIGHT, "camp-mate joins")
	check_eq(w.neutral.creep_state(neighbour), Neutral.State.FIGHT, "camp within the call radius joins")


func test_spell_damage_aggroes_the_camp() -> void:
	var w := _world()
	var creeps := _camp(w, ["creep_aphid", "creep_aphid"], {"guard_radius": 2.0})
	# Far away (out of everyone's sight): only the spell's event can wake them.
	var caster := w.spawn_unit("ant_spitter", 0, H.at(20, 60))
	w.abilities.deal_damage(caster, creeps[0], 5, "test")
	w.neutral.tick()
	check_eq(w.neutral.creep_state(creeps[1]), Neutral.State.FIGHT, "spell damage counts as a hit")


func test_leash_return_and_heal() -> void:
	var w := _world()
	var creeps := _camp(w, ["creep_ladybug"], {"leash_radius": 10.0})
	var bug := creeps[0]
	var runner := w.spawn_unit("yellow_runner", 0, H.at(24, 20))
	_saw(w, "camp_aggro", 20)
	bug.hp = 100
	# Kite away east, far past the leash.
	w.issue(Command.move(w.tick, 0, _ids([runner]), H.at(70, 20)))
	var ev := _saw(w, "creep_returning", 400)
	check_eq(ev.get("id"), bug.id, "gives up at the leash")
	check(Fixed.dist(bug.position, H.at(20, 20)) <= Fixed.from_float(10.5), "turned around near the leash edge")
	ev = _saw(w, "creep_home", 400)
	check_eq(ev.get("id"), bug.id, "walks home")
	check_eq(bug.hp, w.max_hp(bug), "full HP at home")
	check_eq(bug.position, H.at(20, 20), "back on its spot")
	w.run(SCAN_SETTLE)
	check(w.neutral.camps()[0]["fighting"] == false, "camp calms down")


const SCAN_SETTLE := 10


func test_returning_creeps_ignore_hits() -> void:
	var w := _world()
	var creeps := _camp(w, ["creep_ladybug"], {"guard_radius": 3.0, "leash_radius": 12.0})
	var runner := w.spawn_unit("yellow_runner", 0, H.at(22.5, 20))
	_saw(w, "camp_aggro", 20)
	w.issue(Command.move(w.tick, 0, _ids([runner]), H.at(60, 20)))
	_saw(w, "creep_returning", 400)
	# Shoot it on the way home from outside the guard radius.
	var shooter := w.spawn_unit("ant_spitter", 0, creeps[0].position + H.at(0, 4))
	shooter.speed = 0
	w.issue(Command.attack(w.tick, 0, _ids([shooter]), creeps[0].id))
	var hit_while_returning := false
	for t in 60:
		var returning := w.neutral.creep_state(creeps[0]) == Neutral.State.RETURN
		w.step()
		for ev in H.events_of(w, "damaged") + H.events_of(w, "ability_damage"):
			hit_while_returning = hit_while_returning or (returning and ev["id"] == creeps[0].id)
		if returning:
			check(H.events_of(w, "camp_aggro").is_empty(), "no aggro while returning")
			check(w.neutral.creep_state(creeps[0]) != Neutral.State.FIGHT, "keeps walking home while shot")
	check(hit_while_returning, "the shot landed during the return")


func test_sleeping_camp_wakes_only_when_hit() -> void:
	var w := _world()
	w.neutral.night_override = 1
	var creeps := _camp(w, ["creep_aphid", "creep_aphid"])
	check(w.neutral.is_asleep(creeps[0]), "aphids sleep at night")
	var scout := w.spawn_unit("ant_soldier", 0, H.at(23, 20))
	scout.speed = 0
	w.run(30)
	check_eq(w.neutral.creep_state(creeps[0]), Neutral.State.IDLE, "a unit next to sleepers does not wake them")
	w.issue(Command.attack(w.tick, 0, _ids([scout]), creeps[0].id))
	_saw(w, "camp_aggro", 60)
	check(not w.neutral.is_asleep(creeps[1]), "the hit wakes the camp")
	check_eq(w.neutral.creep_state(creeps[1]), Neutral.State.FIGHT, "and it fights")
	w.neutral.night_override = 0
	var w2 := _world()
	var day := _camp(w2, ["creep_aphid"])
	w2.neutral.night_override = 0
	check(not w2.neutral.is_asleep(day[0]), "awake by day")


func test_kill_pays_bounty_and_hero_xp() -> void:
	var w := _world()
	var creeps := _camp(w, ["creep_wasp"])
	var hero := w.spawn_unit("hero_queen_ant", 0, H.at(24, 20))
	var food: int = w.players[0]["food"]
	var minerals: int = w.players[0]["minerals"]
	creeps[0].hp = 1
	w.issue(Command.attack(0, 0, _ids([hero]), creeps[0].id))
	var ev := _saw(w, "bounty", 200)
	var bounty: Dictionary = _real().units["creep_wasp"].creep_bounty
	check_eq(ev.get("player"), 0, "bounty to the killer's owner")
	check_eq(w.players[0]["food"], food + bounty["food"], "food bounty")
	check_eq(w.players[0]["minerals"], minerals + bounty["minerals"], "minerals bounty")
	# Existing XP rules: creep xp (85) x creep_percent 120%, level 1 hero vs level 4 creep = no falloff.
	check_eq(w.heroes.record_of(hero).xp, 85 * 120 / 100, "hero XP from the creep's xp field")
	check_eq(w.neutral.camps()[0]["alive"], 0, "camp cleared")


func test_xp_falls_off_for_high_level_heroes() -> void:
	var w := _world()
	var creeps := _camp(w, ["creep_aphid"])
	var hero := w.spawn_unit("hero_queen_ant", 0, H.at(23, 20))
	var r = w.heroes.record_of(hero)
	w.heroes.add_xp(hero, 2000)   # level 6
	var before: int = r.xp
	creeps[0].hp = 1
	w.issue(Command.attack(w.tick, 0, _ids([hero]), creeps[0].id))
	_saw(w, "bounty", 200)
	# Level 6 hero vs level 1 creep: 100 - 5 x 10 = 50%.
	check_eq(r.xp - before, 25 * 120 / 100 * 50 / 100, "falloff applies to creeps")


func test_drops_become_pickups_heroes_collect() -> void:
	var data = DataLoader.load_dir(DataLoader.default_data_dir())
	data.units["creep_aphid"].creep_drops = [{"item": "item_test_charm", "chance": 100}] as Array[Dictionary]
	var w := World.new(data, 3, 2)
	var creeps := _camp(w, ["creep_aphid"])
	var hero := w.spawn_unit("hero_queen_ant", 0, H.at(23, 20))
	creeps[0].hp = 1
	w.issue(Command.attack(0, 0, _ids([hero]), creeps[0].id))
	var ev := _saw(w, "item_dropped", 200)
	check_eq(ev.get("item"), "item_test_charm", "drop rolled")
	check_eq(w.neutral.pickups().size(), 1, "pickup on the ground")
	var p = w.neutral.pickups()[0]
	w.issue(Command.move(w.tick, 0, _ids([hero]), p.position))
	ev = _saw(w, "item_picked", 200)
	check_eq(ev.get("hero"), hero.id, "hero picks it up")
	check_eq(w.neutral.hero_items(hero), ["item_test_charm"] as Array[String], "in the hero's inventory")
	check(w.neutral.pickups().is_empty(), "gone from the ground")


func test_drop_rolls_are_seeded() -> void:
	var drops: Array = []
	for i in 2:
		var w := _world(77)
		var creeps := _camp(w, ["creep_rhino_ancient", "creep_rhino_ancient", "creep_rhino_ancient", "creep_rhino_ancient"])
		var hero := w.spawn_unit("hero_queen_ant", 0, H.at(23, 20))
		for c in creeps:
			c.hp = 1
			w.issue(Command.attack(0, 0, _ids([hero]), c.id, true))
		_saw(w, "camp_cleared", 600)
		var items: Array[String] = []
		for p in w.neutral.pickups():
			items.append(p.item)
		drops.append(items)
	check_eq(drops[0], drops[1], "same seed, same drops")
	check(not drops[0].is_empty(), "four bosses drop something: %s" % [drops[0]])


func test_camp_respawns_after_timer() -> void:
	var w := _world()
	var creeps := _camp(w, ["creep_aphid", "creep_gnat"], {"respawn": 5.0})
	var hero := w.spawn_unit("hero_queen_ant", 0, H.at(23, 20))
	for c in creeps:
		c.hp = 1
	w.issue(Command.attack(0, 0, _ids([hero]), creeps[0].id))
	w.issue(Command.attack(0, 0, _ids([hero]), creeps[1].id, true))
	var ev := _saw(w, "camp_cleared", 400)
	check_eq(ev.get("respawn_ticks"), 5 * TPS, "respawn timer starts")
	# Hero walks off so the respawn is not blocked.
	w.issue(Command.move(w.tick, 0, _ids([hero]), H.at(60, 20)))
	ev = _saw(w, "camp_respawned", 8 * TPS)
	check(not ev.is_empty(), "camp came back")
	check_eq(w.count_units(-1, "creep_aphid"), 1, "aphid back")
	check_eq(w.count_units(-1, "creep_gnat"), 1, "gnat back")
	var back := w.get_entity(int(ev["units"][0]))
	check_eq(back.position, H.at(20, 20), "at its original spot")
	check_eq(w.neutral.camp_of(back), CAMP, "in its camp")


func test_respawn_waits_for_players_to_leave() -> void:
	var w := _world()
	var creeps := _camp(w, ["creep_aphid"], {"respawn": 2.0})
	var hero := w.spawn_unit("hero_queen_ant", 0, H.at(23, 20))
	creeps[0].hp = 1
	w.issue(Command.attack(0, 0, _ids([hero]), creeps[0].id))
	_saw(w, "camp_cleared", 200)
	w.run(4 * TPS)
	check_eq(w.count_units(-1, "creep_aphid"), 0, "hero standing in the camp blocks the respawn")


func test_camp_without_respawn_stays_empty() -> void:
	var w := _world()
	var creeps := _camp(w, ["creep_aphid"])
	var hero := w.spawn_unit("hero_queen_ant", 0, H.at(23, 20))
	creeps[0].hp = 1
	w.issue(Command.attack(0, 0, _ids([hero]), creeps[0].id))
	_saw(w, "camp_cleared", 200)
	w.issue(Command.move(w.tick, 0, _ids([hero]), H.at(60, 20)))
	w.run(120 * TPS / 10)
	check_eq(w.count_units(-1, "creep_aphid"), 0, "no respawn by default")


func _merc_world() -> Array:
	var w := _world()
	w.spawn_building("ant_hive", 0, H.at(0, 0))
	var nest := w.spawn_building("neutral_wasp_merc_nest", -1, H.at(30, 30))
	return [w, nest]


func test_merc_hire_pays_spawns_and_uses_stock() -> void:
	var setup := _merc_world()
	var w: World = setup[0]
	var nest: Entity = setup[1]
	var near := w.spawn_unit("ant_worker", 0, H.at(30, 36))
	var food: int = w.players[0]["food"]
	w.issue(Command.train(0, 0, nest.id, "creep_hornet"))
	var ev := _saw(w, "hired", 2)
	check_eq(ev.get("unit"), "creep_hornet", "hired")
	var merc := w.get_entity(int(ev["id"]))
	check_eq(merc.owner, 0, "owned by the hiring player")
	check(not w.neutral.is_creep(merc), "a hired unit is not a camp creep")
	check_eq(w.players[0]["food"], food - 160, "paid the offer's cost")
	check_eq(w.neutral.merc_offers(nest)[2]["stock"], 0, "stock used")
	w.issue(Command.train(w.tick, 0, nest.id, "creep_hornet"))
	ev = _saw(w, "rejected", 2)
	check_eq(ev.get("reason"), "out of stock", "only one hornet in stock")
	ev = _saw(w, "merc_restocked", 95 * TPS)
	check_eq(ev.get("unit"), "creep_hornet", "restocks after 90 s")
	check_eq(w.neutral.merc_offers(nest)[2]["stock"], 1, "back in stock")
	check(near != null, "keeps the scout")


func test_merc_hire_needs_a_unit_nearby() -> void:
	var setup := _merc_world()
	var w: World = setup[0]
	var nest: Entity = setup[1]
	w.spawn_unit("ant_worker", 0, H.at(2, 6))
	w.issue(Command.train(0, 0, nest.id, "creep_wasp"))
	var ev := _saw(w, "rejected", 2)
	check_eq(ev.get("reason"), "bring a unit closer to hire", "too far")
	w.issue(Command.train(w.tick, 0, nest.id, "ant_worker"))
	ev = _saw(w, "rejected", 2)
	check(str(ev.get("reason")).begins_with("this camp does not offer"), "only listed offers")


func test_creep_fight_is_deterministic() -> void:
	var hashes: Array[int] = []
	for i in 2:
		var w := _world(5)
		_camp(w, ["creep_hornet", "creep_wasp", "creep_wasp"], {"respawn": 3.0})
		var hero := w.spawn_unit("hero_queen_ant", 0, H.at(40, 20))
		var army: Array[Entity] = [hero]
		for k in 4:
			army.append(w.spawn_unit("ant_soldier", 0, H.at(40, 22 + k)))
		w.issue(Command.attack_move(10, 0, _ids(army), H.at(20, 20)))
		w.run(60 * TPS)
		hashes.append(w.state_hash())
	check_eq(hashes[0], hashes[1], "same seed and commands, same hash")


func test_shipped_maps_register_camps() -> void:
	var maps_dir := ProjectSettings.globalize_path("res://").path_join("../maps").simplify_path()
	var starts := MapSetup.read_faction_starts(DataLoader.default_data_dir())
	for f in DirAccess.get_files_at(maps_dir):
		if f.get_extension() != "json":
			continue
		var m: MapData = MapData.load_file(maps_dir.path_join(f))
		var w := World.new(_real(), 1, m.players)
		MapSetup.populate(w, m, {0: "ants", 1: "spiders"}, starts)
		check_eq(w.neutral.camps().size(), m.creep_camps.size(), "%s: every camp registered" % f)
		var members := 0
		for c in w.neutral.camps():
			members += int(c["alive"])
		var in_camps := 0
		for u in m.units:
			if u.has("camp"):
				in_camps += 1
		check_eq(members, in_camps, "%s: every creep in its camp" % f)
