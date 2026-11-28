## Loot: data, drops from kills, camps and caches, pickup by walking over or
## right-click, picker priority, every pickup kind's effect, buff stacking,
## venom charges, despawn, and a determinism hash over a scripted session.
extends "test_case.gd"

const H = preload("helpers.gd")
const DataLoader = preload("res://sim/data_loader.gd")
const GameData = preload("res://sim/game_data.gd")
const LootDefs = preload("res://sim/loot_defs.gd")
const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")
const World = preload("res://sim/world.gd")
const Fixed = preload("res://sim/fixed.gd")

const LOOT_FIXTURES := "res://sim/tests/fixtures_loot"


static func _data() -> GameData:
	var data := DataLoader.load_dirs([ProjectSettings.globalize_path(H.FIXTURES),
		ProjectSettings.globalize_path(H.HERO_FIXTURES), ProjectSettings.globalize_path(LOOT_FIXTURES)])
	assert(data.is_valid(), "loot fixtures invalid: %s" % [data.errors])
	return data


static func _world(seed_value: int = 1) -> World:
	var w := H.with_rules(World.new(_data(), seed_value, 2), {"loot": true})
	H.rich(w, 0)
	H.rich(w, 1)
	return w


func _consumed(w: World) -> Array[Dictionary]:
	return H.events_of(w, "pickup_consumed")


func _rejected(w: World, reason: String) -> bool:
	return H.events_of(w, "rejected").any(func(ev) -> bool: return ev["reason"] == reason)


## `killer` kills `victim` with a direct hit inside a step (events need a step).
func _kill(w: World, killer: Entity, victim: Entity) -> void:
	victim.hp = 1
	w.issue(Command.attack(w.tick, killer.owner, [killer.id] as Array[int], victim.id))
	H.step_until(w, "died", 200)


# --- Data ---

func test_real_loot_data() -> void:
	var data := DataLoader.load_dir(DataLoader.default_data_dir())
	check(data.is_valid(), "real data valid: %s" % [data.errors])
	check(data.pickups.size() >= 10, "pickups loaded (%d)" % data.pickups.size())
	var kinds := {}
	for p: LootDefs.PickupDef in data.pickups.values():
		kinds[p.kind] = true
		check(not p.icon.is_empty() and not p.description.is_empty(), "%s has icon and description" % p.id)
		check(not LootDefs.tooltip(p).contains("{"), "%s tooltip filled: %s" % [p.id, LootDefs.tooltip(p)])
		if p.kind in ["meat", "resin", "spore", "poison"]:
			check(data.abilities.has(p.ability), "%s effect is a hidden ability" % p.id)
	check_eq(kinds.size(), 7, "all seven kinds")
	var w := World.new(data, 1, 2)
	check_eq(w.loot.table_for_unit("hero_queen_ant"), "loot_hero", "heroes")
	check_eq(w.loot.table_for_unit("hero_queen_ant_hybrid"), "loot_hero", "hero forms too")
	check_eq(w.loot.table_for_unit("ant_major"), "loot_army_tier2", "tier 2 beats tag:ground")
	check_eq(w.loot.table_for_unit("ant_broodling"), "loot_summoned", "summons drop nothing")
	check_eq(w.loot.table_for_unit("ant_rhino_beetle"), "loot_capital", "capitals")
	check_eq(w.loot.table_for_unit("ant_worker"), "loot_worker", "workers")


func test_loader_rejects_unknown_pickup_in_table() -> void:
	var data := _data()
	LootDefs.add_table({"for": ["ant_worker"], "drops": [{"pickup": "no_such_pickup", "chance": 50}]}, "bad", "x.json", data)
	LootDefs.validate_refs(data)
	check(data.errors.any(func(e: String) -> bool: return e.contains("unknown pickup 'no_such_pickup'")), "ref checked")


# --- Drops ---

func test_kill_drops_from_the_unit_table() -> void:
	var w := _world()
	var a := w.spawn_unit("ant_soldier", 0, H.at(0, 0))
	var b := w.spawn_unit("ant_soldier", 1, H.at(1, 0))
	var at := b.position
	_kill(w, a, b)
	var drops := H.events_of(w, "pickup_dropped")
	check_eq(drops.size(), 3, "meat + 2 crystals (unit id table wins over tag:melee)")
	check(drops.size() > 0 and drops[0]["pos"] == at and drops[0]["source"] == "ant_soldier", "at the death spot")
	# The killer stands on the spot, so it may already have walked over some.
	check_eq(w.loot.pickups().size() + _consumed(w).size(), 3, "on the ground or eaten by the killer")


func test_tag_tables_and_no_loot_from_own_kills() -> void:
	var w := _world()
	var q := w.spawn_unit("hero_test_queen", 0, H.at(0, 0))
	var foe := w.spawn_unit("hero_test_queen", 1, H.at(1.5, 0))
	_kill(w, q, foe)
	var drops := H.events_of(w, "pickup_dropped")
	check(drops.size() == 1 and drops[0]["pickup_type"] == "tl_core", "tag:hero (priority 5) beats tag:melee: %s" % [drops])
	var w2 := _world()
	var x := w2.spawn_unit("ant_soldier", 0, H.at(0, 0))
	x.hp = 1
	w2.abilities.deal_damage(null, x, 5, "")
	w2.step()
	check(w2.loot.pickups().is_empty(), "no killer, no loot")


func test_camp_and_cache_drops_are_seeded() -> void:
	var w1 := _world(3)
	var w2 := _world(3)
	var a := w1.drop_loot("camp:test", H.at(5, 5))
	var b := w2.drop_loot("camp:test", H.at(5, 5))
	check(a.size() > 0 and a.size() < 20, "weighted pool with a chance of nothing (%d)" % a.size())
	var ta := w1.loot.pickups().map(func(g) -> String: return g.type)
	var tb := w2.loot.pickups().map(func(g) -> String: return g.type)
	check_eq(ta, tb, "same seed, same loot")
	check(ta.count("tl_spore") > ta.count("tl_meat"), "weights count (30 vs 10)")
	check_eq(w1.drop_loot("camp:unknown", Vector2i.ZERO).size(), 0, "unknown matcher drops nothing")
	check_eq(w1.spawn_pickup("no_such", Vector2i.ZERO), -1, "unknown pickup refused")


# --- Picking up ---

func test_walking_over_consumes_meat() -> void:
	var w := _world()
	var u := w.spawn_unit("ant_soldier", 0, H.at(0, 0))
	u.hp = 20
	w.spawn_pickup("tl_meat", H.at(5, 0))
	var food: int = w.players[0]["food"]
	w.issue(Command.move(w.tick, 0, [u.id] as Array[int], H.at(8, 0)))
	var ev := H.step_until(w, "pickup_consumed", 200)
	check(not ev.is_empty() and ev["unit"] == u.id, "walked over it")
	check_eq(w.players[0]["food"], food + 7, "food home")
	check(w.loot.pickups().is_empty(), "gone")
	w.run(Fixed.seconds_to_ticks(2) + 2)
	check(u.hp > 20 + 80, "healed about 100 over 2 s (%d)" % u.hp)


func test_right_click_walks_to_it() -> void:
	var w := _world()
	var u := w.spawn_unit("ant_soldier", 0, H.at(0, 0))
	var id := w.spawn_pickup("tl_crystal", H.at(6, 0))
	var minerals: int = w.players[0]["minerals"]
	w.issue(Command.pickup(w.tick, 0, [u.id] as Array[int], id))
	var ev := H.step_until(w, "pickup_consumed", 200)
	check(not ev.is_empty() and ev["unit"] == u.id, "consumed after walking")
	check_eq(w.players[0]["minerals"], minerals + 30, "crystal minerals")
	var w2 := _world()
	var worker := w2.spawn_unit("ant_worker", 0, H.at(0, 0))
	var v := w2.spawn_pickup("tl_poison", H.at(4, 0))
	w2.issue(Command.pickup(w2.tick, 0, [worker.id] as Array[int], v))
	w2.step()
	check(_rejected(w2, "these units cannot use that"), "workers have no attack to poison")


func test_picker_priority() -> void:
	var w := _world()
	var near := w.spawn_unit("ant_soldier", 0, H.at(0.6, 0))
	var far := w.spawn_unit("ant_soldier", 0, H.at(-0.8, 0))
	w.spawn_pickup("tl_resin", H.at(0, 0))
	w.step()
	check(_consumed(w).size() == 1 and _consumed(w)[0]["unit"] == near.id, "nearest unit")
	far.hp = 10
	w.spawn_pickup("tl_meat", H.at(0, 0))
	w.step()
	check(_consumed(w).size() == 1 and _consumed(w)[0]["unit"] == far.id, "meat goes to the wounded")
	var q := w.spawn_unit("hero_test_queen", 0, H.at(0, -1.2))
	w.spawn_pickup("tl_xp", H.at(0, 0))
	w.step()
	check(_consumed(w).size() == 1 and _consumed(w)[0]["unit"] == q.id, "essence goes to the hero")
	w.spawn_pickup("tl_nectar", H.at(0, 0))
	w.step()
	check(_consumed(w).size() == 1 and _consumed(w)[0]["unit"] == q.id, "nectar only to units with mana")
	var foe := w.spawn_unit("ant_soldier", 1, H.at(20, 0))
	w.spawn_pickup("tl_core", H.at(20, 0.3))
	w.step()
	check(_consumed(w).is_empty(), "hero-only core ignores a plain unit")
	check(foe.alive, "(still there)")


# --- Effects ---

func test_resin_buff_and_stacking() -> void:
	var w := _world()
	var u := w.spawn_unit("ant_soldier", 0, H.at(0, 0))
	var base := w._armor(u)
	w.spawn_pickup("tl_resin", u.position)
	w.step()
	check_eq(w._armor(u), base + 3, "+3 armor through the buff path")
	w.spawn_pickup("tl_resin", u.position)
	w.step()
	check_eq(w._armor(u), base + 3, "the same resin refreshes, no stacking")
	for i in 3:
		w.spawn_pickup("tl_resin_stack", u.position)
		w.step()
	check_eq(w._armor(u), base + 3 + 2 * 2, "a stacking resin adds up to max_stacks 2, and combines with the other")
	w.run(Fixed.seconds_to_ticks(5) + 1)
	check_eq(w._armor(u), base, "all expired")


func test_spore_speed_and_derived_path() -> void:
	var w := _world()
	var u := w.spawn_unit("ant_soldier", 0, H.at(0, 0))
	var base := u.speed
	w.spawn_pickup("tl_spore", u.position)
	w.step()
	w.step()
	check_eq(u.speed, base * 150 / 100, "+50% speed")


func test_venom_charges() -> void:
	var w := _world()
	var u := w.spawn_unit("ant_soldier", 0, H.at(0, 0))
	var foe := w.spawn_unit("ant_soldier", 1, H.at(1, 0))
	foe.hp = 5000
	w.spawn_pickup("tl_poison", u.position)
	w.step()
	check_eq(w.loot.venom_of(u).get("hits"), 3, "3 charged hits")
	w.spawn_pickup("tl_poison", u.position)
	w.step()
	check_eq(w.loot.venom_of(u).get("hits"), 5, "a second vial adds up to max_hits 5")
	w.issue(Command.attack(w.tick, 0, [u.id] as Array[int], foe.id))
	var hits := 0
	for t in 600:
		w.step()
		hits += H.events_of(w, "venom_hit").size()
		if w.abilities.buffs_of(foe).any(func(b) -> bool: return b.ability_id == "tl_poison"):
			pass
		if not H.events_of(w, "venom_ended").is_empty():
			break
	check_eq(hits, 5, "five poisoned hits")
	check(w.loot.venom_of(u).is_empty(), "charge spent")
	var w2 := _world()
	var v := w2.spawn_unit("ant_soldier", 0, H.at(0, 0))
	w2.spawn_pickup("tl_poison", v.position)
	w2.step()
	var ended := H.step_until(w2, "venom_ended", Fixed.seconds_to_ticks(10) + 5)
	check(not ended.is_empty() and ended["reason"] == "expired", "unused venom wears off")


func test_essence_hero_xp_and_evolution_xp() -> void:
	var w := _world()
	var q := w.spawn_unit("hero_test_queen", 0, H.at(0, 0))
	w.spawn_pickup("tl_xp", q.position)
	w.step()
	check_eq(w.heroes.record_of(q).xp, 150, "hero XP")
	check_eq(w.heroes.level_of(q), 2, "levelled")
	var s := w.spawn_unit("ant_soldier", 0, H.at(10, 0))
	w.spawn_pickup("tl_xp", s.position)
	w.step()
	check_eq(w.loot.evolution_xp(s), 150, "evolution XP banked on a plain unit")
	check(not H.events_of(w, "evolution_xp").is_empty(), "event for the client")


func test_nectar_restores_mana() -> void:
	var w := _world()
	var q := w.spawn_unit("hero_test_queen", 0, H.at(0, 0))
	q.ability_state.mana_milli = 0
	w.spawn_pickup("tl_nectar", q.position)
	w.step()
	check(w.abilities.mana(q) >= 80, "80 mana (plus a tick of regen)")


func test_despawn() -> void:
	var w := _world()
	w.spawn_pickup("tl_crystal", H.at(30, 30))
	var ev := H.step_until(w, "pickup_expired", 100)
	check(not ev.is_empty() and w.tick <= Fixed.seconds_to_ticks(2) + 1, "rots after 2 s")
	check(w.loot.pickups().is_empty(), "gone")


# --- Determinism ---

func test_queries_do_not_change_state() -> void:
	var w := _world()
	var u := w.spawn_unit("ant_soldier", 0, H.at(0, 0))
	w.spawn_pickup("tl_meat", H.at(9, 9))
	w.step()
	var h := w.state_hash()
	w.loot.pickups()
	w.loot.venom_of(u)
	w.loot.evolution_xp(u)
	w.loot.can_pick(u, "tl_poison")
	w.loot.table_for_unit("ant_soldier")
	w.loot.tooltip("tl_meat")
	check_eq(w.state_hash(), h, "read-only")


## Kills, a camp roll, walking over, right-click, venom and despawn: the same
## seed and commands end on the same hash (the one reported).
static func scripted_session(seed_value: int) -> Array:
	var w := _world(seed_value)
	var q := w.spawn_unit("hero_test_queen", 0, H.at(0, 0))
	var s := w.spawn_unit("ant_soldier", 0, H.at(0, 2))
	var foes: Array[Entity] = []
	for i in 3:
		var f := w.spawn_unit("ant_soldier", 1, H.at(4 + i, 1))
		f.hp = 30
		foes.append(f)
	w.drop_loot("camp:test", H.at(-6, 0))
	w.spawn_pickup("tl_poison", H.at(0, 3))
	var script := [
		[0, Command.attack_move(0, 0, [q.id, s.id] as Array[int], H.at(10, 1))],
		[200, Command.move(200, 0, [q.id] as Array[int], H.at(-6, 0))],
		[260, Command.pickup(260, 0, [s.id] as Array[int], 1)],
	]
	var counts := {}
	for t in 500:
		for entry: Array in script:
			if entry[0] == w.tick:
				w.issue(entry[1])
		w.step()
		for ev in w.events:
			if str(ev["type"]).begins_with("pickup_") or str(ev["type"]).begins_with("venom_"):
				counts[ev["type"]] = int(counts.get(ev["type"], 0)) + 1
	return [w.state_hash(), counts]


func test_scripted_session_is_deterministic() -> void:
	var r1 := scripted_session(7)
	var r2 := scripted_session(7)
	check_eq(r1[0], r2[0], "same seed and commands, same hash")
	var counts: Dictionary = r1[1]
	for type in ["pickup_dropped", "pickup_consumed", "venom_charged", "venom_hit"]:
		check(int(counts.get(type, 0)) > 0, "session exercised %s: %s" % [type, counts])
	print("    loot session hash (seed 7): %d  events %s" % [r1[0], counts])
