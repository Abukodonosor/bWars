## Air layer rules (docs/AIR.md) that test_air_tunnels, test_terrain,
## test_separation and test_ballistic do not already cover: ground melee never
## reaches flyers, flyers collide only with flyers and block nothing, enemy
## area effects skip flyers unless the filter names air, flyers never dig,
## hover units stay on the ground layer, and flying heroes load as flyers.
extends "test_case.gd"

const H = preload("helpers.gd")
const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")
const Fixed = preload("res://sim/fixed.gd")
const Abilities = preload("res://sim/abilities.gd")
const CollisionDef = preload("res://sim/collision_def.gd")
const DataLoader = preload("res://sim/data_loader.gd")


## Even a melee attack whose data lists air cannot reach up from the ground;
## the same attack on a flyer can (bee and hornet dogfights).
func test_ground_melee_never_hits_air() -> void:
	var w := H.make_world(1)
	var soldier := w.spawn_unit("ant_soldier", 0, H.at(0, 20))
	var flyer := w.spawn_unit("ant_flyer", 0, H.at(1, 20))
	var enemy_flyer := w.spawn_unit("ant_flyer", 1, H.at(2, 20))
	w.data.units["ant_soldier"].attack_targets.append("air")
	w.data.units["ant_flyer"].attack_targets.append("air")
	check(not w.can_attack(soldier, enemy_flyer), "ground melee stays grounded whatever the data says")
	check(w.can_attack(flyer, enemy_flyer), "air melee fights air when its data allows")
	w.data.units["ant_soldier"].attack_targets.erase("air")
	w.data.units["ant_flyer"].attack_targets.erase("air")
	check(not w.can_attack(flyer, enemy_flyer), "and only then")


## A flyer parked on a ground unit stays there (different layers), two
## flyers on one spot are pushed apart.
func test_flyers_collide_only_with_flyers() -> void:
	var w := H.make_world(1)
	var walker := w.spawn_unit("ant_soldier", 0, H.at(0, 24))
	var over := w.spawn_unit("ant_flyer", 0, H.at(0, 24))
	var a := w.spawn_unit("ant_flyer", 0, H.at(10, 24))
	var b := w.spawn_unit("ant_flyer", 0, H.at(10, 24))
	w.run(20)
	check(Fixed.dist(walker.position, over.position) < walker.radius,
		"flyer and walker overlap freely (%d)" % Fixed.dist(walker.position, over.position))
	check(Fixed.dist(a.position, b.position) >= (a.radius + b.radius) / 2,
		"two flyers separate (%d)" % Fixed.dist(a.position, b.position))
	check_eq(over.layer, CollisionDef.LAYER_AIR, "flyer is on the air layer")


## An idle flyer with blocks_pathing set in memory still never marks the
## ground grid: a walker goes straight under it.
func test_flyers_block_nothing() -> void:
	var w := H.make_world(1)
	var flyer := w.spawn_unit("ant_flyer", 0, H.at(0, 30))
	flyer.blocks_pathing = true
	var walker := w.spawn_unit("ant_soldier", 0, H.at(0, 24))
	w.run(5)
	check(not flyer.nav_blocked, "a flyer never blocks the ground grid")
	w.issue(Command.move(w.tick, 0, [walker.id] as Array[int], H.at(0, 36)))
	w.run(200)
	check_eq(walker.position, H.at(0, 36), "the walker passes under it")


## Enemy area effects reach flyers only when the filter names air; allies
## (heals, buffs) always.
func test_enemy_area_effects_skip_flyers_unless_filtered_air() -> void:
	var w := H.make_world(1)
	var caster := w.spawn_unit("ant_soldier", 0, H.at(0, 20))
	var friend := w.spawn_unit("ant_flyer", 0, H.at(1, 20))
	var foe := w.spawn_unit("ant_flyer", 1, H.at(2, 20))
	var foe_walker := w.spawn_unit("ant_soldier", 1, H.at(3, 20))
	var none: Array[String] = []
	var air: Array[String] = ["ground", "air"]
	check(not Abilities._area_reaches(caster, foe, none), "a ground blast misses the bee overhead")
	check(Abilities._area_reaches(caster, foe, air), "unless the effect says it reaches air")
	check(Abilities._area_reaches(caster, friend, none), "ally heals and buffs reach own flyers")
	check(Abilities._area_reaches(caster, foe_walker, none), "ground enemies are always in reach")


## Tunnels are dug, not flown: a flyer never digs, even tagged digger.
func test_flyers_never_dig() -> void:
	var w := H.make_world(1)
	H.rich(w, 0)
	var flyer := w.spawn_unit("ant_flyer", 0, H.at(0, 20))
	w.data.units["ant_flyer"].tags.append("digger")
	w.data.units["ant_flyer"].tags.append("builder")
	check(not w._can_build(flyer, "ant_tunnel_mouth"), "no flying diggers")
	check(w._can_build(flyer, "chitin_forge"), "a builder-tagged flyer builds")
	w.data.units["ant_flyer"].tags.erase("digger")
	w.data.units["ant_flyer"].tags.erase("builder")
	check(not w._can_build(flyer, "chitin_forge"), "an untagged flyer cannot build")


## Shipped data: hover units are ground-layer low flyers with a drawn height,
## flying heroes load as air, every flyer has a flight height for the
## client's shadow, and no ground melee lists air.
func test_shipped_air_data() -> void:
	var data = DataLoader.load_dir(DataLoader.default_data_dir())
	check(data.is_valid(), "data valid: %s" % [data.errors])
	for id: String in data.units:
		var u = data.units[id]
		if u.air:
			check(u.flight_height > 0, "%s flies at a height" % id)
			check_eq(u.layer, CollisionDef.LAYER_AIR, "%s collides in the air" % id)
		if u.has_tag("hover"):
			check(not u.air and u.flight_height > 0, "%s hovers low on the ground layer" % id)
		if not u.air and u.attack_damage > 0 and not u.is_ranged():
			check(not u.attack_targets.has("air"), "%s: ground melee lists no air" % id)
	for id in ["hero_queen_bee", "hero_hornet_warlord"]:
		if data.units.has(id):
			check(data.units[id].air, "%s flies" % id)
