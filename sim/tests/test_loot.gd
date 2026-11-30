## Loot: data, drops from kills, camps and caches, pickup by walking over or
## right-click, and picker priority. Effects and determinism are in
## test_loot_2.gd.
extends "test_loot_base.gd"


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
