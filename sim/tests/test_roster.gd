## Unit roster mechanics (docs/UNIT_ROSTER.md) on the shipped data: catapult
## min range and splash, kamikaze contact and death bursts, trap placement
## and trigger, fluid pools that slow and burn, the berserker's frenzy and
## last stand, healing workers, chain mutation with tier gates, the roster
## shape per faction, and a mixed-army determinism hash.
extends "test_case.gd"

const H = preload("helpers.gd")
const RB = preload("roster_battle.gd")
const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")
const World = preload("res://sim/world.gd")
const Fixed = preload("res://sim/fixed.gd")
const GameData = preload("res://sim/game_data.gd")

## Final state hash of the mixed-army battle; printed for the report.
static var last_mixed_hash := 0


func _world() -> World:
	var w := World.new(RB.data_for(), 3, 2)
	H.rich(w, 0)
	H.rich(w, 1)
	return w


func _ids(e: Entity) -> Array[int]:
	return [e.id] as Array[int]


func _count(w: World, type_id: String, owner: int = -2) -> int:
	var n := 0
	for e in w.entities():
		if e.type_id == type_id and (owner == -2 or e.owner == owner):
			n += 1
	return n


func test_catapult_min_range_and_splash() -> void:
	var w := _world()
	var cat := w.spawn_unit("ant_bombardier_beetle", 0, H.at(0, 0))
	var close := w.spawn_unit("spider_trapdoor", 1, H.at(2.5, 0))
	close.ability_state = null
	w.issue(Command.hold(0, 1, _ids(close)))
	w.issue(Command.hold(0, 0, _ids(cat)))
	w.run(60)
	check(H.events_of(w, "attack_windup").filter(func(ev): return ev["attacker"] == cat.id).is_empty(),
		"no shot at a target inside the minimum range")
	# Three spiders bunched at range 7: one lobbed shot splashes them all.
	var w2 := _world()
	var cat2 := w2.spawn_unit("ant_bombardier_beetle", 0, H.at(0, 0))
	var bunch: Array[Entity] = []
	for p in [Vector2(7, 0), Vector2(7, 0.9), Vector2(7, -0.9)]:
		var e := w2.spawn_unit("spider_weaver", 1, H.at(p.x, p.y))
		w2.issue(Command.hold(0, 1, _ids(e)))
		bunch.append(e)
	w2.issue(Command.attack(0, 0, _ids(cat2), bunch[0].id))
	var hit := H.step_until(w2, "projectile_impact", 200)
	check(not hit.is_empty(), "the shot lands")
	var damaged := 0
	for e in bunch:
		if e.hp < w2.max_hp(e):
			damaged += 1
	check_eq(damaged, 3, "splash hits the whole bunch")


func test_kamikaze_bursts_on_contact_and_on_death() -> void:
	var w := _world()
	var b := w.spawn_unit("ant_burster", 0, H.at(0, 0))
	var foes: Array[Entity] = []
	for y in [0.0, 1.0, -1.0]:
		var f := w.spawn_unit("spider_trapdoor", 1, H.at(3, y))
		w.issue(Command.hold(0, 1, _ids(f)))
		foes.append(f)
	w.issue(Command.attack(0, 0, _ids(b), foes[0].id))
	var died := H.step_until(w, "died", 200)
	check_eq(died.get("id"), b.id, "the Burster dies in its own blast")
	w.step()
	var hurt := 0
	for f in foes:
		if f.hp < w.max_hp(f):
			hurt += 1
	check_eq(hurt, 3, "the blast and the death burst splash every neighbour")
	# Shot down before contact: the death burst still hurts enemies next to it.
	var w2 := _world()
	var b2 := w2.spawn_unit("ant_burster", 0, H.at(0, 0))
	b2.hp = 1
	b2.attack_cooldown = 1000000
	var near := w2.spawn_unit("spider_trapdoor", 1, H.at(1.2, 0))
	near.ability_state = null
	var shooter := w2.spawn_unit("spider_weaver", 1, H.at(0, -4))
	w2.issue(Command.hold(0, 0, _ids(b2)))
	w2.issue(Command.hold(0, 1, _ids(near)))
	w2.issue(Command.attack(0, 1, _ids(shooter), b2.id))
	var shot := H.step_until(w2, "died", 200)
	check_eq(shot.get("id"), b2.id, "the Burster is shot down")
	check(near.hp < w2.max_hp(near), "its death burst still hurts the enemy next to it")


func test_kamikaze_blows_up_on_a_building() -> void:
	var w := _world()
	var b := w.spawn_unit("ant_burster", 0, H.at(0, 0))
	var mound := w.spawn_building("ant_spitter_mound", 1, H.at(5, 0))
	mound.attack_cooldown = 100000
	w.issue(Command.attack(0, 0, _ids(b), mound.id))
	H.step_until(w, "died", 300)
	check(not b.alive, "the Burster is spent on the building")
	check(mound.hp < w.data.buildings["ant_spitter_mound"].hp, "the building took the acid blast")


func test_trap_placement_and_trigger() -> void:
	var w := _world()
	var sw := w.spawn_unit("spider_snare_weaver", 0, H.at(0, 0))
	sw.ability_state.autocast.clear()
	w.issue(Command.cast(0, 0, _ids(sw), "spider_lay_web_trap", -1, H.at(4, 0)))
	w.run(10)
	check_eq(_count(w, "spider_snare_trap", 0), 1, "a web trap is laid")
	var trap: Entity = null
	for e in w.entities():
		if e.type_id == "spider_snare_trap":
			trap = e
	var soldier := w.spawn_unit("ant_soldier", 1, H.at(10, 0))
	check(not w.can_attack(soldier, trap), "a trap cannot be attacked")
	w.issue(Command.move(w.tick, 1, _ids(soldier), H.at(-6, 0)))
	var rooted := false
	for i in 200:
		w.step()
		if w.abilities.is_rooted(soldier):
			rooted = true
			break
	check(rooted, "stepping on the trap roots the soldier")
	w.run(2)
	check_eq(_count(w, "spider_snare_trap"), 0, "the trap is spent")


func test_fluid_pools_slow_and_burn() -> void:
	var w := _world()
	var rl := w.spawn_unit("ant_resin_layer", 0, H.at(0, 0))
	rl.ability_state.autocast.clear()
	var victim := w.spawn_unit("spider_trapdoor", 1, H.at(5, 0))
	w.issue(Command.hold(0, 1, _ids(victim)))
	var base := victim.speed
	w.issue(Command.cast(0, 0, _ids(rl), "ant_sticky_resin", -1, victim.position))
	w.run(10)
	check_eq(_count(w, "ant_resin_pool", 0), 1, "a resin pool is poured")
	check(victim.speed <= base / 2, "the pool slows enemies inside by 50%% (%d of %d)" % [victim.speed, base])
	check(w.abilities.attack_cooldown(victim, 100) > 100, "and slows their attacks")
	w.run(Fixed.TICK_RATE * 13)
	check_eq(_count(w, "ant_resin_pool"), 0, "the pool dries up after 12 s")
	check_eq(victim.speed, base, "speed is back once it is gone")
	# Acid Pool: damage over time inside.
	var hp := victim.hp
	w.issue(Command.cast(w.tick, 0, _ids(rl), "ant_acid_pool", -1, victim.position))
	w.run(Fixed.TICK_RATE * 3)
	check(victim.hp <= hp - 15, "the acid puddle burns (%d -> %d)" % [hp, victim.hp])
	check(not w.can_attack(victim, _first(w, "ant_acid_puddle")), "a puddle cannot be attacked")


func _first(w: World, type_id: String) -> Entity:
	for e in w.entities():
		if e.type_id == type_id:
			return e
	return null


func test_berserker_frenzy_and_last_stand() -> void:
	var w := _world()
	var ba := w.spawn_unit("ant_bullet_ant", 0, H.at(0, 0))
	var dummy := w.spawn_unit("ant_rhino_beetle", 1, H.at(1.6, 0))
	dummy.ability_state.autocast.clear()
	w.issue(Command.hold(0, 1, _ids(dummy)))
	var cd0 := w.abilities.attack_cooldown(ba, 100)
	var dmg0 := w.abilities.attack_damage(ba, 100)
	w.issue(Command.attack(0, 0, _ids(ba), dummy.id))
	w.run(Fixed.TICK_RATE * 3)
	check(w.abilities.attack_cooldown(ba, 100) < cd0, "Frenzy speeds up its attacks after a few stings")
	ba.hp = w.max_hp(ba) / 3
	w.run(2)
	check(w.abilities.attack_damage(ba, 100) >= dmg0 + 40, "Last Stand: +40%% damage below half health")


func test_healing_worker_heals_a_wounded_soldier() -> void:
	var w := _world()
	var worker := w.spawn_unit("ant_worker", 0, H.at(0, 0))
	var soldier := w.spawn_unit("ant_soldier", 0, H.at(2, 0))
	soldier.hp = 60
	w.run(Fixed.TICK_RATE * 2)
	check(soldier.hp > 60, "an idle worker's Healing Spit autocasts on a wounded soldier (%d)" % soldier.hp)
	check(w.abilities.mana(worker) < w.data.units["ant_worker"].mana, "and spends energy doing it")


func test_chain_mutation_and_tier_gates() -> void:
	var w := _world()
	var forge := w.spawn_building("ant_chitin_forge", 0, H.at(0, 0))
	# Tier 2 castes need the main base at tier 2 (the in-place upgrade).
	w.spawn_building("ant_great_mound", 0, H.at(-12, 0))
	var soldier := w.spawn_unit("ant_soldier", 0, H.at(4, 0))
	w.issue(Command.mutate(0, 0, soldier.id, forge.id, "mut_ant_soldier_to_bullet_ant"))
	w.step()
	var refused := H.events_of(w, "rejected")
	check(refused.size() == 1 and str(refused[0]["reason"]).to_lower().begins_with("requires"),
		"Soldier -> Bullet Ant is refused without a Beetle Pen: %s" % [refused])
	w.spawn_building("ant_beetle_pen", 0, H.at(0, 12))
	w.issue(Command.mutate(w.tick, 0, soldier.id, forge.id, "mut_ant_soldier_to_bullet_ant"))
	w.run(Fixed.TICK_RATE * 40)
	check_eq(_count(w, "ant_bullet_ant", 0), 1, "a Soldier mutates a second time into a Bullet Ant")
	check_eq(w.data.find_mutation("ant_worker", "ant_chitin_forge").to_unit, "ant_soldier",
		"right-clicking a worker into the Forge still makes a Soldier")
	# Worker -> Soldier -> Major chain, and spiders' Weaver -> Snare Weaver.
	check_eq(w.data.find_mutation("ant_soldier", "ant_caste_chamber").to_unit, "ant_major", "Soldier -> Major")
	check_eq(w.data.find_mutation("spider_weaver", "spider_mutation_tower").to_unit, "spider_snare_weaver", "Weaver -> Snare Weaver")
	check_eq(w.data.find_mutation("spider_widow", "spider_mutation_tower").to_unit, "spider_spitting_sniper", "Widow -> Spitting Spider")


func test_roster_shape_per_faction() -> void:
	var data := RB.data_for()
	for faction in ["ants", "spiders"]:
		var tiers := {1: 0, 2: 0, 3: 0}
		var capitals := 0
		for id: String in data.units:
			var u: GameData.UnitDef = data.units[id]
			if u.faction != faction or u.has_tag("worker") or u.has_tag("summoned") or u.has_tag("healer") \
					or u.has_tag("hero") or id.begins_with("red_") or id.begins_with("yellow_"):
				continue
			if RB.cost(data, id) <= 1:
				continue
			if u.has_tag("capital"):
				capitals += 1
				continue
			tiers[u.tier] += 1
			check(not u.abilities.is_empty() or u.has_tag("ranged") or u.has_tag("melee"), "%s has a role" % id)
		# 2 T1, then at least 4 T2 and 3 T3 (the archer line added a fifth T2
		# and more T3 types; docs/UNIT_ROSTER.md).
		check_eq(tiers[1], 2, "%s: 2 T1 combat types" % faction)
		check(tiers[2] >= 4 and tiers[3] >= 3, "%s: at least 4 T2 and 3 T3 combat types: %s" % [faction, tiers])
		check_eq(capitals, 1, "%s: one capital" % faction)
		var archer_aa := false
		for id: String in data.units:
			var a: GameData.UnitDef = data.units[id]
			if a.faction == faction and a.has_tag("archer") and a.can_target_air():
				archer_aa = true
		check(archer_aa, "%s: an archer that hits air" % faction)


func test_mixed_army_is_deterministic() -> void:
	var data := RB.data_for()
	var a := RB.army(data, [["ant_soldier", 0.25], ["ant_spitter", 0.15], ["ant_burster", 0.15], ["ant_resin_layer", 0.15],
		["ant_bullet_ant", 0.15], ["ant_herald", 0.15]], 1500)
	var b := RB.army(data, [["spider_trapdoor", 0.2], ["spider_weaver", 0.15], ["spider_snare_weaver", 0.15],
		["spider_wolf", 0.15], ["spider_balloon_bomber", 0.15], ["spider_orb_weaver", 0.2]], 1500)
	var r1 := RB.fight(data, a, b, RB.Formation.LINE, RB.Formation.CLUMP, "", 1200, 11)
	var r2 := RB.fight(data, a, b, RB.Formation.LINE, RB.Formation.CLUMP, "", 1200, 11)
	check_eq(r1.hash, r2.hash, "same armies, seed and orders give the same final state")
	check(r1.ticks > 40, "the battle actually ran")
	last_mixed_hash = r1.hash
	print("        mixed-army hash %d after %d ticks (winner %d)" % [r1.hash, r1.ticks, r1.winner])
