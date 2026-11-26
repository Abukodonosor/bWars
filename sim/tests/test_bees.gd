## Hive of the Meadow (docs/BEES.md) on the shipped data: flying workers that
## gather and build, mutation of a flyer inside a building, the hover frontline
## that ground melee can reach, honey pools that slow walkers but not flyers,
## the Sting Bomber's dive, webs that ground bees, flying heroes, the roster
## shape and a start on the shipped map.
extends "test_case.gd"

const H = preload("helpers.gd")
const RB = preload("roster_battle.gd")
const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")
const World = preload("res://sim/world.gd")
const Fixed = preload("res://sim/fixed.gd")
const GameData = preload("res://sim/game_data.gd")
const CollisionDef = preload("res://sim/collision_def.gd")


func _world() -> World:
	var w := World.new(RB.data_for(), 5, 2)
	H.rich(w, 0)
	H.rich(w, 1)
	return w


func _ids(e: Entity) -> Array[int]:
	return [e.id] as Array[int]


func test_worker_bees_fly_gather_and_build() -> void:
	var w := _world()
	var hive := w.spawn_building("bee_hive", 0, H.at(0, 0))
	var node := w.spawn_resource("food", 500, H.at(10, 0))
	var bee := w.spawn_unit("bee_worker", 0, H.at(3, 3))
	check(bee.air, "worker bees fly")
	var food0: int = w.players[0].get("food", 0)
	w.issue(Command.gather(0, 0, _ids(bee), node.id))
	w.run(Fixed.TICK_RATE * 20)
	check(w.players[0].get("food", 0) > food0, "it brings nectar home to the hive")
	check(hive.alive, "hive stands")
	var builder := w.spawn_unit("bee_worker", 0, H.at(-6, 6))
	w.issue(Command.build(w.tick, 0, builder.id, "bee_wax_forge", H.at(-10, 10)))
	var started := H.step_until(w, "construction_started", 400)
	check(not started.is_empty(), "a builder-tagged flyer raises a building")


func test_flyer_mutates_in_a_building() -> void:
	var w := _world()
	var forge := w.spawn_building("bee_wax_forge", 0, H.at(0, 0))
	var bee := w.spawn_unit("bee_worker", 0, H.at(4, 4))
	w.issue(Command.mutate(0, 0, bee.id, forge.id, "mut_bee_worker_to_stinger_archer"))
	var done := H.step_until(w, "mutated", Fixed.TICK_RATE * 40)
	check(not done.is_empty(), "the Worker Bee flies in and mutates")
	var archers := H.ids_of(w, 0, "bee_stinger_archer")
	check_eq(archers.size(), 1, "out comes a Stinger Archer")
	if archers.size() == 1:
		check(w.get_entity(archers[0]).air, "and it flies")


func test_hover_frontline_is_on_the_ground_layer() -> void:
	var w := _world()
	var guard := w.spawn_unit("bee_guard", 0, H.at(0, 0))
	var bumble := w.spawn_unit("bee_bumblebee", 0, H.at(3, 0))
	var soldier := w.spawn_unit("ant_soldier", 1, H.at(1, 0))
	var wasp := w.spawn_unit("bee_wasp_raider", 0, H.at(0, 3))
	check(not guard.air and guard.layer == CollisionDef.LAYER_GROUND, "Guard Bees hover on the ground layer")
	check(w.data.units["bee_guard"].flight_height > 0, "but are drawn floating")
	check(w.can_attack(soldier, guard) and w.can_attack(soldier, bumble), "ground melee reaches the hover frontline")
	check(not w.can_attack(soldier, wasp), "but not the real flyers")


func test_honey_pool_slows_walkers_not_flyers() -> void:
	var w := _world()
	var dripper := w.spawn_unit("bee_honey_dripper", 0, H.at(0, 0))
	var walker := w.spawn_unit("ant_soldier", 1, H.at(4, 0))
	var flyer := w.spawn_unit("ant_alate", 1, H.at(4, 1))
	w.issue(Command.hold(0, 1, [walker.id, flyer.id] as Array[int]))
	w.issue(Command.cast(0, 0, _ids(dripper), "bee_honey_drop", -1, H.at(4, 0.5)))
	w.run(10)
	check(walker.speed < w.data.units["ant_soldier"].speed, "the soldier wades in honey")
	check(flyer.speed >= w.data.units["ant_alate"].speed * 9 / 10, "the Alate flies over it")


func test_sting_bomber_dives_and_dies() -> void:
	var w := _world()
	var bomber := w.spawn_unit("bee_sting_bomber", 0, H.at(0, 0))
	var foes: Array[Entity] = []
	for y in [0.0, 1.0, -1.0]:
		var f := w.spawn_unit("ant_soldier", 1, H.at(3, y))
		w.issue(Command.hold(0, 1, _ids(f)))
		foes.append(f)
	w.issue(Command.attack(0, 0, _ids(bomber), foes[0].id))
	var died := H.step_until(w, "died", 200)
	check_eq(died.get("id"), bomber.id, "the Sting Bomber dies in its own dive")
	w.step()
	var hurt := 0
	for f in foes:
		if f.hp < w.max_hp(f):
			hurt += 1
	check_eq(hurt, 3, "its blast splashes the clump")


func test_silk_snare_grounds_bees() -> void:
	var w := _world()
	var weaver := w.spawn_unit("spider_snare_weaver", 1, H.at(0, 0))
	var bee := w.spawn_unit("bee_stinger_archer", 0, H.at(5, 0))
	var soldier := w.spawn_unit("ant_soldier", 1, H.at(5, 1))
	w.issue(Command.hold(0, 0, _ids(bee)))
	w.issue(Command.cast(0, 1, _ids(weaver), "spider_silk_snare", -1, bee.position))
	var grounded := false
	for i in 40:
		w.step()
		if not bee.air:
			grounded = true
			break
	check(grounded, "the snare pulls the bee down")
	check(w.can_attack(soldier, bee), "where ground melee reaches it")


func test_bee_heroes_fly() -> void:
	var w := _world()
	for id in ["hero_queen_bee", "hero_hornet_warlord"]:
		var h := w.spawn_unit(id, 0, H.at(0, 0))
		check(h.air, "%s flies" % id)
	var soldier := w.spawn_unit("ant_soldier", 1, H.at(1, 0))
	var queen := w.get_entity(H.ids_of(w, 0, "hero_queen_bee")[0])
	check(not w.can_attack(soldier, queen), "ground melee cannot reach the Queen")


## docs/BEES.md: 9 combat types (T1 3, T2 2 + the T3 elites), two healers,
## one capital, anti-air in T1, and most of the army in the air.
func test_roster_shape() -> void:
	var data := RB.data_for()
	var combat := 0
	var air := 0
	var healers := 0
	var capitals := 0
	var t1_aa := false
	for id: String in data.units:
		var u: GameData.UnitDef = data.units[id]
		if u.faction != "bees" or u.has_tag("worker") or u.has_tag("summoned") or u.has_tag("hero") \
				or u.has_tag("super"):
			continue
		if u.has_tag("healer"):
			healers += 1
			continue
		combat += 1
		if u.air:
			air += 1
		if u.has_tag("capital"):
			capitals += 1
		if u.tier == 1 and u.can_target_air():
			t1_aa = true
		check(u.has_tag("diurnal"), "%s is diurnal" % id)
	check(combat >= 7 and combat <= 9, "7-9 combat types (%d)" % combat)
	check(air * 3 >= combat * 2, "most of the army flies (%d of %d)" % [air, combat])
	check_eq(healers, 2, "single-target and area healer")
	check_eq(capitals, 1, "one capital")
	check(t1_aa, "tier 1 anti-air")
	check(data.factions.has("bees") and data.factions["bees"].worker == "bee_worker", "faction pack")


func test_bees_start_on_the_shipped_map() -> void:
	var w := _world()
	w.spawn_faction_start(0, "bees", H.at(0, 0))
	check_eq(H.ids_of(w, 0, "bee_hive").size(), 1, "a hive")
	check_eq(H.ids_of(w, 0, "bee_worker").size(), 5, "five Worker Bees")
