## Neutral plants and monster tricks: puffball bursts, pitcher pulls, rooted
## plants, the queen wasp's drones and regrowing brambles (sim/neutral.gd).
extends "test_case.gd"

const H = preload("helpers.gd")
const NF = preload("neutral_fixtures.gd")
const Entity = preload("res://sim/entity.gd")
const Command = preload("res://sim/command.gd")
const Fixed = preload("res://sim/fixed.gd")

const TPS := Fixed.TICK_RATE

func test_puffball_bursts_into_a_poison_cloud() -> void:
	var w := NF.world()
	var g := NF.camp(w, ["creep_puffball"])
	var puff: Entity = g["units"][0]
	var near := w.spawn_unit("ant_soldier", 0, puff.position + H.at(1.5, 0))
	var far := w.spawn_unit("ant_soldier", 0, puff.position + H.at(9, 0))
	near.speed = 0
	far.speed = 0
	puff.hp = 1
	w.issue(Command.attack(0, 0, NF.ids([near]), puff.id))
	var ev := H.step_until(w, "death_burst", 100)
	check_eq(ev.get("ability"), "creep_spore_burst", "bursts on death")
	var hp := near.hp
	w.issue(Command.stop(w.tick, 0, NF.ids([near, far])))
	w.run(2 * TPS)
	check(near.hp < hp, "the cloud poisons what stood next to it (%d -> %d)" % [hp, near.hp])
	check_eq(far.hp, w.max_hp(far), "out of the cloud: untouched")


func test_pitcher_plant_pulls_its_victim_in() -> void:
	var w := NF.world()
	var g := NF.camp(w, ["creep_pitcher_plant"])
	var plant: Entity = g["units"][0]
	var prey := w.spawn_unit("ant_worker", 0, plant.position + H.at(4.5, 0))
	prey.speed = 0
	var before := Fixed.dist(prey.position, plant.position)
	var ev := H.step_until(w, "knocked_back", 200)
	check_eq(ev.get("id"), prey.id, "the lure lands")
	check(Fixed.dist(prey.position, plant.position) < before, "pulled toward the pitcher")
	check_eq(plant.position, H.at(17, 23), "the plant itself never moves")


func test_rooted_plant_ignores_what_it_cannot_reach() -> void:
	var w := NF.world()
	var g := NF.camp(w, ["creep_flytrap"])
	var trap: Entity = g["units"][0]
	var scout := w.spawn_unit("ant_worker", 0, trap.position + H.at(4, 0))
	scout.speed = 0
	w.run(60)
	check_eq(trap.position, H.at(17, 23), "stays rooted")
	check(scout.hp == w.max_hp(scout), "cannot bite what is out of reach")
	check(H.events_of(w, "creep_returning").is_empty(), "no return loop for rooted plants")


func test_queen_wasp_calls_drones_while_fighting() -> void:
	var w := NF.world()
	var g := NF.camp(w, ["creep_queen_wasp"], [], {"difficulty": "boss"})
	var hero := w.spawn_unit("hero_queen_ant", 0, g["units"][0].position + H.at(3, 0))
	hero.speed = 0
	var ev := H.step_until(w, "summoned", 200)
	check_eq(ev.get("unit"), "creep_wasp_drone", "drones called")
	check_eq(w.count_units(-1, "creep_wasp_drone"), 3, "three of them")


func test_bramble_regrows_after_its_timer() -> void:
	var w := NF.world()
	var b := w.spawn_building("neutral_bramble", -1, H.at(20, 20))
	w._kill(b, -1)
	w.neutral.tick()
	w.run(179 * TPS)
	check(w.entities().filter(func(e: Entity) -> bool: return e.type_id == "neutral_bramble").is_empty(), "still cleared")
	var ev := H.step_until(w, "structure_regrown", 2 * TPS)
	check_eq(ev.get("type_id"), "neutral_bramble", "regrew after 180 s")
	check_eq(ev.get("pos"), H.at(20, 20), "in the same place")
