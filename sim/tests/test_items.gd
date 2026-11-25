## Items: data loading and validation, pickup and drop, slot rules, stat
## recompute and stacking, consumables and shared cooldowns, active items,
## shops, death drops, resurrect charms, tomes, teleports, giving, and a
## determinism hash over a scripted session.
extends "test_case.gd"

const H = preload("helpers.gd")
const DataLoader = preload("res://sim/data_loader.gd")
const GameData = preload("res://sim/game_data.gd")
const Items = preload("res://sim/items.gd")
const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")
const World = preload("res://sim/world.gd")
const Fixed = preload("res://sim/fixed.gd")
const AbilityState = preload("res://sim/ability_state.gd")

const ITEM_FIXTURES := "res://sim/tests/fixtures_items"
const BEARER := "hero_test_bearer"


static func _data() -> GameData:
	var data := DataLoader.load_dirs([ProjectSettings.globalize_path(H.FIXTURES),
		ProjectSettings.globalize_path(H.HERO_FIXTURES), ProjectSettings.globalize_path(ITEM_FIXTURES)])
	assert(data.is_valid(), "item fixtures invalid: %s" % [data.errors])
	return data


static func _world(seed_value: int = 1) -> World:
	var w := World.new(_data(), seed_value, 2)
	H.rich(w, 0)
	H.rich(w, 1)
	return w


func _hero(w: World, x := 0.0, y := 0.0, owner := 0) -> Entity:
	return w.spawn_unit(BEARER, owner, H.at(x, y))


## Puts an item straight into the hero's bag (through a ground pickup in range).
func _give_item(w: World, e: Entity, item: String, charges := -1) -> void:
	var g := w.spawn_item_drop(item, e.position, charges)
	w.issue(Command.pickup_item(w.tick, e.owner, e.id, g))
	w.step()


func _rejected(w: World, reason: String) -> bool:
	return H.events_of(w, "rejected").any(func(ev) -> bool: return ev["reason"] == reason)


func _kill(w: World, e: Entity) -> void:
	e.hp = 1
	var foe := w.spawn_unit("ant_soldier", 1, e.position + H.at(1, 0))
	w.issue(Command.attack(w.tick, 1, [foe.id] as Array[int], e.id))
	H.step_until(w, "died")
	foe.alive = false


# --- Data ---

func test_real_items_load_and_reference_real_abilities() -> void:
	var data := DataLoader.load_dir(DataLoader.default_data_dir())
	check(data.is_valid(), "real data valid: %s" % [data.errors])
	check(data.items.size() >= 40, "about 30 items plus a dozen artifacts (%d)" % data.items.size())
	var artifacts := 0
	for it: Items.ItemDef in data.items.values():
		check(not it.icon.is_empty(), "%s has an icon id" % it.id)
		check(not it.description.is_empty(), "%s has a description" % it.id)
		check(it.icon_color.begins_with("#") and not it.school.is_empty(), "%s has a colour and school" % it.id)
		check(not Items.tooltip(it).contains("{"), "%s tooltip fully filled: %s" % [it.id, Items.tooltip(it)])
		for ab in it.granted():
			check(data.abilities.has(ab), "%s grants a real ability %s" % [it.id, ab])
		if it.slot == "artifact":
			artifacts += 1
			check(not it.active.is_empty() or not it.abilities.is_empty(), "%s gives a spell or aura" % it.id)
	check(artifacts >= 12, "a dozen spell artifacts (%d)" % artifacts)
	for b: GameData.BuildingDef in data.buildings.values():
		if b.shop != null:
			for e: Dictionary in b.shop.stock:
				check(data.items.has(e["item"]), "%s sells a real item" % b.id)
	check(data.buildings.has("neutral_merchant_stand") and data.buildings["neutral_merchant_stand"].shop != null,
		"neutral merchant is a shop")


func test_loader_rejects_unknown_item_ability_and_stock() -> void:
	var data := _data()
	Items.add_item({"id": "item_broken", "active": "no_such_ability", "slot": "artifact"}, "item_broken", "x.json", data)
	var shop := Items.parse_shop({"range": 2, "stock": [{"item": "no_such_item", "count": 1}]}, "y.json", data)
	(data.buildings["test_shop"] as GameData.BuildingDef).shop = shop
	Items.validate_refs(data)
	check(data.errors.any(func(e: String) -> bool: return e.contains("unknown ability 'no_such_ability'")), "ability ref")
	check(data.errors.any(func(e: String) -> bool: return e.contains("unknown item 'no_such_item'")), "stock ref")


func test_tooltip_placeholders() -> void:
	var data := _data()
	check_eq(Items.tooltip(data.items["item_t_blade"]), "+10 damage, +5 strength.", "filled")


# --- Slots ---

func test_slots_open_with_level() -> void:
	var w := _world()
	var e := _hero(w)
	check_eq(w.inventory.capacity(e), 4, "4 base slots")
	var slots := w.inventory.slots_of(e)
	check_eq(slots.size(), 6, "six on the card")
	check(slots[4].get("locked", false) and slots[5].get("locked", false), "two locked")
	w.heroes.add_xp(e, 250)  # level 3
	check_eq(w.inventory.capacity(e), 5, "unlock at 3")
	w.heroes.add_xp(e, 450)  # level 5
	check_eq(w.inventory.capacity(e), 6, "unlock at 5")
	var real := World.new(DataLoader.load_dir(DataLoader.default_data_dir()), 1, 2)
	var queen := real.spawn_unit("hero_queen_ant", 0, Vector2i.ZERO)
	check_eq(real.inventory.capacity(queen), 5, "Queen starts with 5")
	real.heroes.add_xp(queen, 4400)  # level 9: Royal Satchel
	check_eq(real.inventory.capacity(queen), 6, "sixth at level 9")


func test_pickup_walks_to_the_item() -> void:
	var w := _world()
	var e := _hero(w)
	var g := w.spawn_item_drop("item_t_blade", H.at(6, 0))
	check(H.has_event(w, "item_dropped") or w.inventory.ground_items().size() == 1, "on the ground")
	w.issue(Command.pickup_item(w.tick, 0, e.id, g))
	var ev := H.step_until(w, "item_picked", 200)
	check(not ev.is_empty(), "picked up after walking")
	check_eq(ev.get("slot"), 0, "first slot")
	check_eq(w.inventory.item_in(e, 0), "item_t_blade", "in the bag")
	check(w.inventory.ground_items().is_empty(), "gone from the ground")
	check(Fixed.dist(e.position, H.at(6, 0)) <= e.radius + w.inventory.PICKUP_RANGE, "hero walked there")


func test_pickup_cancelled_by_new_order() -> void:
	var w := _world()
	var e := _hero(w)
	var g := w.spawn_item_drop("item_t_blade", H.at(8, 0))
	w.issue(Command.pickup_item(w.tick, 0, e.id, g))
	w.step()
	w.issue(Command.move(w.tick, 0, [e.id] as Array[int], H.at(-5, 0)))
	w.run(120)
	check_eq(w.inventory.item_in(e, 0), "", "not picked up")
	check_eq(w.inventory.ground_items().size(), 1, "still on the ground")


func test_drop_move_and_slot_rules() -> void:
	var w := _world()
	var e := _hero(w)
	_give_item(w, e, "item_t_blade")
	_give_item(w, e, "item_t_boots")
	w.issue(Command.move_item(w.tick, 0, e.id, 0, 3))
	w.step()
	check_eq(w.inventory.item_in(e, 3), "item_t_blade", "moved to slot 3")
	w.issue(Command.move_item(w.tick, 0, e.id, 3, 5))
	w.step()
	check(_rejected(w, "that slot is locked"), "slot 5 locked at level 1")
	w.issue(Command.move_item(w.tick, 0, e.id, 3, 1))
	w.step()
	check_eq(w.inventory.item_in(e, 1), "item_t_blade", "swapped into 1")
	check_eq(w.inventory.item_in(e, 3), "item_t_boots", "swap partner")
	# Unique: a second pair of boots is refused.
	var g := w.spawn_item_drop("item_t_boots", e.position)
	w.issue(Command.pickup_item(w.tick, 0, e.id, g))
	w.step()
	check(_rejected(w, "only one item_t_boots per hero"), "unique per hero")
	# Level requirement.
	var c := w.spawn_item_drop("item_t_cursed", e.position)
	w.issue(Command.pickup_item(w.tick, 0, e.id, c))
	w.step()
	check(_rejected(w, "requires hero level 3"), "level gate")
	# Full bag.
	_give_item(w, e, "item_t_plate")
	_give_item(w, e, "item_t_relic")
	var f := w.spawn_item_drop("item_t_fang", e.position)
	w.issue(Command.pickup_item(w.tick, 0, e.id, f))
	w.step()
	check(_rejected(w, "inventory full"), "4 of 4 used")
	# Drop puts it at the hero's feet.
	w.issue(Command.drop_item(w.tick, 0, e.id, 1))
	w.step()
	var drop := H.events_of(w, "item_dropped")
	check(not drop.is_empty() and drop[0]["item"] == "item_t_blade" and drop[0]["pos"] == e.position, "dropped at feet")
	check_eq(w.inventory.item_in(e, 1), "", "slot emptied")


func test_stackable_items_merge() -> void:
	var w := _world()
	var e := _hero(w)
	_give_item(w, e, "item_t_potion")
	_give_item(w, e, "item_t_potion")
	check_eq(w.inventory.charges_in(e, 0), 2, "stacked in one slot")
	check_eq(w.inventory.item_in(e, 1), "", "second slot free")
	_give_item(w, e, "item_t_potion", 2)
	check_eq(w.inventory.charges_in(e, 0), 3, "topped up to max_stack")
	check_eq(w.inventory.charges_in(e, 1), 1, "overflow in a new slot")


# --- Stats ---

func test_stats_recompute_through_attributes() -> void:
	var w := _world()
	var e := _hero(w)
	var base := w.heroes.stats(e)
	var hp_before := e.hp
	_give_item(w, e, "item_t_blade")  # +10 damage, +5 str (primary)
	var st := w.heroes.stats(e)
	check_eq(st.str_pts, base.str_pts + 5, "strength feeds attributes")
	check_eq(st.damage_bonus, base.damage_bonus + 10 + 5, "flat damage plus primary attribute damage")
	check_eq(st.max_hp, base.max_hp + 5 * 25, "25 HP per strength")
	check_eq(e.hp, hp_before + 125, "current HP grows with the maximum")
	_give_item(w, e, "item_t_plate")  # +3 armor, +100 hp
	check_eq(w.heroes.stats(e).armor_bonus, base.armor_bonus + 3, "armor")
	check_eq(w.heroes.max_hp(e), base.max_hp + 125 + 100, "flat HP")
	_give_item(w, e, "item_t_boots")  # +1.0 speed, +20% attack speed
	check_eq(w.heroes.stats(e).speed_bonus, Fixed.speed_per_tick(1.0), "move speed")
	check_eq(w.heroes.stats(e).attack_speed_pct, base.attack_speed_pct + 20, "attack speed")
	w.step()
	check_eq(e.speed, (w.data.units[BEARER] as GameData.UnitDef).speed + Fixed.speed_per_tick(1.0), "speed applied")
	w.issue(Command.drop_item(w.tick, 0, e.id, 0))
	w.step()
	check_eq(w.heroes.stats(e).damage_bonus, base.damage_bonus, "damage back after dropping")
	check(e.hp <= w.heroes.max_hp(e), "HP clamped to the lower maximum")


func test_flat_bonuses_stack_before_percent_buffs() -> void:
	var w := _world()
	var e := _hero(w)
	var raw: int = (w.data.units[BEARER] as GameData.UnitDef).attack_damage
	_give_item(w, e, "item_t_blade")
	var flat: int = raw + w.heroes.bonus_damage(e)
	check_eq(w.abilities.attack_damage(e, raw), flat, "no buffs: base + attributes + item")
	var b := AbilityState.Buff.new()
	b.key = "test#0"
	b.ability_id = "test_nuke"
	b.type = "stat_mod"
	b.stat = "damage"
	b.mul_delta = 50
	b.ticks_left = 100
	e.ability_state.buffs.append(b)
	check_eq(w.abilities.attack_damage(e, raw), flat * 150 / 100, "+50% applies to the whole flat sum")


func test_hybrid_form_and_items_add_up() -> void:
	var w := World.new(_data(), 1, 2)
	var q := w.spawn_unit("hero_test_queen", 0, Vector2i.ZERO)
	w.heroes.add_xp(q, 1000)  # level 6: hybrid form (+10 agi), item slot unlock
	var before := w.heroes.stats(q)
	_give_item(w, q, "item_t_boots")
	check_eq(w.inventory.capacity(q), 1, "test queen: 0 base + 1 unlock")
	check_eq(w.heroes.stats(q).attack_speed_pct, before.attack_speed_pct + 20, "form and item both count")


func test_tomes_are_permanent() -> void:
	var w := _world()
	var e := _hero(w)
	var base := w.heroes.stats(e).str_pts
	_give_item(w, e, "item_t_tome")
	w.issue(Command.use_item(w.tick, 0, e.id, 0))
	w.step()
	check_eq(w.inventory.item_in(e, 0), "", "tome consumed")
	check_eq(w.heroes.stats(e).str_pts, base + 3, "+3 strength for good")
	check_eq(w.inventory.tome_attributes(e)["str"], 3, "reported")
	_give_item(w, e, "item_t_molt")
	w.issue(Command.use_item(w.tick, 0, e.id, 0))
	w.step()
	check_eq(w.heroes.level_of(e), 2, "molt grants a level")


# --- Using items ---

func test_consumable_heals_and_shares_cooldown() -> void:
	var w := _world()
	var e := _hero(w)
	_give_item(w, e, "item_t_potion")
	_give_item(w, e, "item_t_potion_big")
	e.hp = 100
	w.issue(Command.use_item(w.tick, 0, e.id, 0))
	var used := H.step_until(w, "item_used", 5)
	check(not used.is_empty(), "item_used event")
	check_eq(used.get("charges"), 0, "last charge")
	check_eq(e.hp, 300, "healed 200")
	check_eq(w.inventory.item_in(e, 0), "", "potion used up")
	check_eq(w.inventory.cooldown_left(e, 1), Fixed.seconds_to_ticks(5), "big potion shares the group cooldown")
	check_eq(w.abilities.cooldown_left(e, "item_t_heal_big"), Fixed.seconds_to_ticks(5), "its ability shows the same wait")
	w.issue(Command.use_item(w.tick, 0, e.id, 1))
	w.step()
	check(_rejected(w, "item is on cooldown"), "shared cooldown blocks")
	w.issue(Command.cast(w.tick, 0, [e.id] as Array[int], "item_t_heal_big"))
	w.step()
	check(_rejected(w, "ability is on cooldown"), "direct cast obeys it too")
	w.run(Fixed.seconds_to_ticks(5) - 3)  # two ticks went to the rejected attempts
	check_eq(w.inventory.cooldown_left(e, 1), 1, "one tick to go")
	w.step()
	check_eq(w.inventory.cooldown_left(e, 1), 0, "item ready")
	check_eq(w.abilities.cooldown_left(e, "item_t_heal_big"), 0, "ability ready on the same tick")
	w.issue(Command.use_item(w.tick, 0, e.id, 1))
	check(not H.step_until(w, "item_used", 5).is_empty(), "usable right after the cooldown")
	check_eq(w.inventory.item_in(e, 1), "", "big potion drunk")
	check_eq(w.spawn_item_drop("no_such_item", Vector2i.ZERO), -1, "unknown drops are refused")


func test_active_item_casts_its_ability() -> void:
	var w := _world()
	var e := _hero(w)
	var foe := w.spawn_unit("ant_soldier", 1, H.at(4, 0))
	foe.hp = 1000
	_give_item(w, e, "item_t_wand")
	check(w.abilities.abilities_of(e).has("item_t_bolt"), "granted to the ability system")
	check_eq(w.inventory.item_spells(e)[0]["ability"], "item_t_bolt", "shown for the spell area")
	w.issue(Command.use_item(w.tick, 0, e.id, 0, foe.id))
	var used := H.step_until(w, "item_used", 40)
	check(not used.is_empty(), "fired")
	check_eq(foe.hp, 900, "100 spell damage")
	check_eq(w.inventory.charges_in(e, 0), 1, "one charge spent")
	w.issue(Command.use_item(w.tick, 0, e.id, 0, foe.id))
	w.step()
	check(_rejected(w, "item is on cooldown"), "10 s cooldown")
	w.run(Fixed.seconds_to_ticks(10))
	w.issue(Command.use_item(w.tick, 0, e.id, 0, foe.id))
	check(not H.step_until(w, "item_used", 40).is_empty(), "second charge")
	check_eq(w.inventory.item_in(e, 0), "", "wand used up")
	check(not w.abilities.abilities_of(e).has("item_t_bolt"), "ability gone with the item")
	check_eq(w.abilities.level_of(e, "item_t_bolt"), 0, "rank removed")


func test_passive_and_aura_items_grant_abilities() -> void:
	var w := _world()
	var e := _hero(w)
	_give_item(w, e, "item_t_fang")
	_give_item(w, e, "item_t_ward")
	var abs := w.abilities.abilities_of(e)
	check(abs.has("item_t_sting") and abs.has("item_t_ward"), "on-hit and aura granted")
	check_eq(w.heroes.aura_radius_bonus(e), Fixed.from_float(2.0), "aura radius stat")
	var ally := w.spawn_unit("ant_soldier", 0, H.at(2, 0))
	w.step()
	check_eq(w._armor(ally), 2 + 1 + 3, "item aura stacks with the hero's own aura (+1)")
	var foe := w.spawn_unit("ant_soldier", 1, H.at(1.5, 0))
	foe.hp = 1000
	w.issue(Command.attack(w.tick, 0, [e.id] as Array[int], foe.id))
	H.step_until(w, "attack_hit", 60)
	w.step()
	check(w.abilities.buffs_of(foe).any(func(b) -> bool: return b.ability_id == "item_t_sting"), "hits poison")


# --- Shops ---

func test_buy_and_sell() -> void:
	var w := _world()
	var shop := w.spawn_building("test_shop", 0, H.at(0, 0))
	var e := _hero(w, 10, 0)
	w.issue(Command.buy_item(w.tick, 0, e.id, shop.id, "item_t_potion"))
	w.step()
	check(_rejected(w, "too far from the shop"), "range")
	e.position = H.at(3, 0)
	var food: int = w.players[0]["food"]
	w.issue(Command.buy_item(w.tick, 0, e.id, shop.id, "item_t_potion"))
	w.step()
	var ev := H.events_of(w, "item_bought")
	check(not ev.is_empty() and ev[0]["stock"] == 1, "bought, one left")
	check_eq(w.players[0]["food"], food - 50, "paid")
	w.issue(Command.buy_item(w.tick, 0, e.id, shop.id, "item_t_potion"))
	w.step()
	w.issue(Command.buy_item(w.tick, 0, e.id, shop.id, "item_t_potion"))
	w.step()
	check(_rejected(w, "out of stock"), "shelf empty")
	check_eq(w.inventory.charges_in(e, 0), 2, "two potions stacked")
	w.run(Fixed.seconds_to_ticks(2))
	check_eq(w.inventory.shop_stock(shop)[0]["count"], 1, "restocked one")
	w.issue(Command.buy_item(w.tick, 0, e.id, shop.id, "item_t_plate"))
	w.step()
	check(_rejected(w, "requires chitin_forge") or _rejected(w, "requires %s" % w.data.buildings["chitin_forge"].name),
		"stock requirement")
	w.issue(Command.buy_item(w.tick, 0, e.id, shop.id, "item_t_cursed"))
	w.step()
	check(_rejected(w, "requires hero level 3"), "level gate at the shop")
	var minerals: int = w.players[0]["minerals"]
	w.issue(Command.buy_item(w.tick, 0, e.id, shop.id, "item_t_blade"))
	w.step()
	check_eq(w.players[0]["minerals"], minerals - 100, "blade paid")
	w.issue(Command.sell_item(w.tick, 0, e.id, 1, shop.id))
	w.step()
	check_eq(w.players[0]["minerals"], minerals - 50, "sold back at 50%")
	check(not H.events_of(w, "item_sold").is_empty(), "item_sold event")
	w.issue(Command.sell_item(w.tick, 0, e.id, 0, shop.id))
	w.step()
	check_eq(w.players[0]["food"], food - 100 + 50, "a stack of 2 potions sells for 2 x 25")
	# Enemy heroes cannot use a faction shop; anyone can use the neutral merchant.
	var foe := _hero(w, 3, 2, 1)
	w.issue(Command.buy_item(w.tick, 1, foe.id, shop.id, "item_t_blade"))
	w.step()
	check(_rejected(w, "not your shop"), "faction shop is private")
	var merchant := w.spawn_building("test_merchant", -1, H.at(20, 0))
	foe.position = H.at(23, 0)
	w.issue(Command.buy_item(w.tick, 1, foe.id, merchant.id, "item_t_boots"))
	w.step()
	check_eq(w.inventory.item_in(foe, 0), "item_t_boots", "neutral merchant serves anyone")
	w.issue(Command.sell_item(w.tick, 1, foe.id, 0, merchant.id))
	w.step()
	check(_rejected(w, "this shop does not buy items"), "buys: false")


# --- Death ---

func test_death_drops_items_unless_kept() -> void:
	var w := _world()
	var e := _hero(w)
	w.heroes.add_xp(e, 250)  # level 3 for the cursed charm
	_give_item(w, e, "item_t_blade")
	_give_item(w, e, "item_t_relic")
	_give_item(w, e, "item_t_cursed")
	var at := e.position
	_kill(w, e)
	check(H.has_event(w, "item_destroyed"), "the cursed charm is destroyed")
	var r = w.heroes.heroes_of(0)[0]
	check(r.dead, "hero died")
	var ground := w.inventory.ground_items()
	check_eq(ground.size(), 1, "only the blade drops")
	check(ground.size() == 1 and ground[0].item == "item_t_blade" and Fixed.dist(ground[0].position, at) < Fixed.SCALE * 2,
		"at the death spot")
	check(ground.size() == 1 and ground[0].source == "death", "source death")
	check_eq(w.inventory.slots_of(w.get_entity(-1)).size(), 6, "query on nothing is safe")
	var kept = w.inventory._hero_bags.get(0)
	check(kept != null and kept.slots[1] != null and kept.slots[1].item == "item_t_relic", "relic kept in the record's bag")
	check(kept != null and kept.slots[2] == null, "cursed charm destroyed")


func test_kept_items_survive_revive() -> void:
	var w := _world()
	var altar := w.spawn_building("test_altar", 0, H.at(10, 10))
	(w.data.buildings["test_altar"] as GameData.BuildingDef).produces.append(BEARER)
	var e := _hero(w)
	_give_item(w, e, "item_t_relic")
	_kill(w, e)
	w.issue(Command.revive(w.tick, 0, altar.id, BEARER))
	var ev := H.step_until(w, "hero_revived", 400)
	check(not ev.is_empty(), "revived")
	var back: Entity = w.get_entity(ev.get("id", -1))
	check(back != null and w.inventory.item_in(back, 0) == "item_t_relic", "relic still carried")
	check(back != null and w.heroes.stats(back).int_pts == w.heroes.def_of(w.heroes.record_of(back)).derived(1)["int"] + 4,
		"and its stats")


func test_resurrect_charm() -> void:
	var w := _world()
	var e := _hero(w, 3, 3)
	_give_item(w, e, "item_t_ankh")
	_give_item(w, e, "item_t_blade")
	_kill(w, e)
	check(w.inventory.ground_items().is_empty(), "nothing dropped: the hero will rise")
	var ev := H.step_until(w, "hero_revived", 60)
	check(not ev.is_empty() and ev.get("item") == "item_t_ankh", "revived by the charm")
	var back: Entity = w.get_entity(ev.get("id", -1))
	check(back != null and Fixed.dist(back.position, H.at(3, 3)) < Fixed.SCALE * 3, "where it fell")
	check(back != null and back.hp == w.heroes.max_hp(back) / 2, "half HP")
	check(back != null and w.inventory.item_in(back, 0) == "" and w.inventory.item_in(back, 1) == "item_t_blade",
		"charm spent, blade kept")


# --- Moving items between heroes and places ---

func test_give_to_own_hero() -> void:
	var w := _world()
	var a := _hero(w)
	var b := w.spawn_unit("hero_test_queen", 0, H.at(1.5, 0))
	w.heroes.add_xp(b, 1000)  # one slot at level 6
	_give_item(w, a, "item_t_blade")
	w.issue(Command.give_item(w.tick, 0, a.id, 0, b.id))
	w.step()
	check_eq(w.inventory.item_in(b, 0), "item_t_blade", "given in range")
	check(not H.events_of(w, "item_given").is_empty(), "item_given event")
	b.position = H.at(10, 0)
	w.issue(Command.give_item(w.tick, 0, b.id, 0, a.id))
	var ev := H.step_until(w, "item_given", 200)
	check(not ev.is_empty(), "walked over and gave it back")
	check_eq(w.inventory.item_in(a, 0), "item_t_blade", "back with the bearer")
	var foe := _hero(w, 1, 1, 1)
	w.issue(Command.give_item(w.tick, 0, a.id, 0, foe.id))
	w.step()
	check(_rejected(w, "give items to an allied hero"), "no gifts to the enemy")


func test_teleport_home() -> void:
	var w := _world()
	var hive := w.spawn_building("ant_hive", 0, H.at(0, 0))
	var e := _hero(w, 40, 0)
	_give_item(w, e, "item_t_scroll")
	w.issue(Command.use_item(w.tick, 0, e.id, 0))
	w.step()
	check_eq(w.inventory.item_in(e, 0), "", "scroll used")
	var ev := H.step_until(w, "item_teleported", 40)
	check(not ev.is_empty(), "teleported after the delay")
	check(Fixed.dist(e.position, hive.position) < hive.radius + Fixed.SCALE * 6, "next to the hive")


func test_special_unit_carries_items() -> void:
	var data := _data()
	(data.units["ant_worker"] as GameData.UnitDef).item_slots = 2
	var w := World.new(data, 1, 2)
	H.rich(w, 0)
	var courier := w.spawn_unit("ant_worker", 0, Vector2i.ZERO)
	check_eq(w.inventory.capacity(courier), 2, "two slots from data")
	_give_item(w, courier, "item_t_potion")
	check_eq(w.inventory.item_in(courier, 0), "item_t_potion", "carried")
	_kill(w, courier)
	w.step()
	check_eq(w.inventory.ground_items().size(), 1, "dropped where it died")


# --- Determinism ---

func test_queries_do_not_change_state() -> void:
	var w := _world()
	var e := _hero(w)
	var shop := w.spawn_building("test_shop", 0, H.at(5, 0))
	w.step()
	var h := w.state_hash()
	w.inventory.slots_of(e)
	w.inventory.bonus_of(e)
	w.inventory.granted_abilities(e)
	w.inventory.shop_stock(shop, 0)
	w.inventory.receive_error(e, "item_t_blade")
	w.abilities.abilities_of(e)
	check_eq(w.state_hash(), h, "read-only queries")


## A scripted session (buy, pick up, use, fight, move, drop, sell) twice
## with one seed must end on the same hash; this hash is the one reported.
## Returns [hash, {item event type: count}].
static func scripted_session(seed_value: int) -> Array:
	var w := _world(seed_value)
	var shop := w.spawn_building("test_shop", 0, H.at(0, 0))
	w.spawn_building("ant_hive", 0, H.at(-20, 0))
	var a := w.spawn_unit(BEARER, 0, H.at(3, 0))
	var foe := w.spawn_unit("ant_soldier", 1, H.at(12, 4))
	foe.hp = 5000
	var wand := w.spawn_item_drop("item_t_wand", H.at(8, 0))
	var fang := w.spawn_item_drop("item_t_fang", H.at(6, 3))
	var script := [
		[0, Command.buy_item(0, 0, a.id, shop.id, "item_t_potion")],
		[1, Command.buy_item(1, 0, a.id, shop.id, "item_t_blade")],
		[2, Command.pickup_item(2, 0, a.id, wand)],
		[60, Command.pickup_item(60, 0, a.id, fang)],
		[120, Command.use_item(120, 0, a.id, 2, foe.id)],
		[200, Command.attack(200, 0, [a.id] as Array[int], foe.id)],
		[260, Command.use_item(260, 0, a.id, 0)],
		[300, Command.move_item(300, 0, a.id, 1, 3)],
		[320, Command.drop_item(320, 0, a.id, 3)],
		[330, Command.move(330, 0, [a.id] as Array[int], H.at(2, 0))],
		[400, Command.sell_item(400, 0, a.id, 2, shop.id)],
	]
	var counts := {}
	for t in 600:
		for entry: Array in script:
			if entry[0] == w.tick:
				w.issue(entry[1])
		w.step()
		for ev in w.events:
			if ev["type"] == "rejected" and OS.has_environment("ITEMS_DEBUG"):
				print(ev)
			if str(ev["type"]).begins_with("item_"):
				counts[ev["type"]] = int(counts.get(ev["type"], 0)) + 1
	return [w.state_hash(), counts]


func test_scripted_session_is_deterministic() -> void:
	var r1 := scripted_session(7)
	var r2 := scripted_session(7)
	check_eq(r1[0], r2[0], "same seed and commands, same hash")
	var counts: Dictionary = r1[1]
	for type in ["item_bought", "item_picked", "item_moved", "item_dropped", "item_sold"]:
		check(int(counts.get(type, 0)) > 0, "session exercised %s: %s" % [type, counts])
	check_eq(int(counts.get("item_used", 0)), 2, "wand and potion both used")
	print("    items session hash (seed 7): %d  events %s" % [r1[0], counts])
