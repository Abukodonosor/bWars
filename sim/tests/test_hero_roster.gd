## The shipped hero roster: three heroes per faction, ranks and forms, tier
## gating and one of each, the mercenary tavern and the avatar providers.
extends "test_case.gd"

const H = preload("helpers.gd")
const Command = preload("res://sim/command.gd")
const DataLoader = preload("res://sim/data_loader.gd")
const Entity = preload("res://sim/entity.gd")
const World = preload("res://sim/world.gd")

const COLONY: Array[String] = ["hero_queen_ant", "hero_carpenter_warlord", "hero_wood_ant_chemist"]
const SILK: Array[String] = ["hero_matriarch_spider", "hero_mantis_assassin", "hero_mole_cricket_digger"]
const MERCS: Array[String] = ["hero_stag_beetle_king", "hero_firefly_sage", "hero_hornet_raider"]
const PENDING: Array[String] = ["hero_house_centipede_bladedancer", "hero_symbiote_mother"]

static var _data = null


static func _real():
	if _data == null:
		_data = DataLoader.load_dir(DataLoader.default_data_dir())
	return _data


func _world() -> World:
	var w := World.new(_real(), 1, 2)
	H.rich(w, 0)
	H.rich(w, 1)
	return w


func test_every_faction_offers_three_heroes() -> void:
	var data = _real()
	check(data.is_valid(), "data valid: %s" % [data.errors])
	for pair in [["ants", "ant_royal_altar", COLONY], ["spiders", "spider_shrine", SILK]]:
		var f = data.factions[pair[0]]
		check_eq(f.max_heroes, 3, "%s hero limit" % pair[0])
		check_eq(f.hero_tiers, [1, 2, 3] as Array[int], "%s hero tiers" % pair[0])
		for hid: String in pair[2]:
			check(data.buildings[pair[1]].produces.has(hid), "%s offers %s" % [pair[1], hid])
	check(data.heroes["hero_mantis_assassin"].allied, "the Mantis is an allied hero")
	for hid in MERCS:
		check(data.heroes[hid].mercenary, "%s is a mercenary" % hid)
		check(data.buildings["neutral_tavern"].produces.has(hid), "tavern offers %s" % hid)
	check(data.units["hero_hornet_raider"].air, "the Hornet flies")


func test_every_hero_has_ranks_forms_and_affinity() -> void:
	var data = _real()
	for hid: String in COLONY + SILK + MERCS + PENDING:
		var h = data.heroes[hid]
		check_eq(h.abilities.size(), 4, "%s: 3 + ultimate" % hid)
		for i in 3:
			check_eq(data.abilities[h.abilities[i]].max_level, 4, "%s: %s has 4 ranks" % [hid, h.abilities[i]])
		check_eq(data.abilities[h.abilities[3]].max_level, 3, "%s: ultimate has 3 ranks" % hid)
		check_eq(h.forms.size(), 2, "%s: two hybrid forms" % hid)
		check_eq([h.forms[0]["level"], h.forms[1]["level"]], [5, 10], "%s: forms at 5 and 10" % hid)
		for f: Dictionary in h.forms:
			check(data.units.has(f["id"]), "%s: form unit %s" % [hid, f["id"]])
		check(["fire", "water", "earth", "metal"].has(h.element), "%s: element" % hid)
		var w := World.new(data, 1, 2)
		var e := w.spawn_unit(hid, 0, Vector2i.ZERO)
		check_eq(w.abilities.level_of(e, "affinity_" + h.element), 1, "%s: affinity owned at level 1" % hid)


func test_second_and_third_hero_need_tiers_and_are_unique() -> void:
	var w := _world()
	w.spawn_building("ant_hive", 0, H.at(-20, -20))
	var altar := w.spawn_building("ant_royal_altar", 0, H.at(0, 0))
	w.issue(Command.train(0, 0, altar.id, "hero_queen_ant"))
	w.step()
	check_eq(altar.production.size(), 1, "first hero at tier 1")
	w.issue(Command.train(w.tick, 0, altar.id, "hero_queen_ant"))
	w.issue(Command.train(w.tick, 0, altar.id, "hero_carpenter_warlord"))
	w.step()
	var reasons: Array = H.events_of(w, "rejected").map(func(e) -> String: return e["reason"])
	check(reasons.has("you already have this hero"), "one of each: %s" % [reasons])
	check(reasons.has("requires a tier 2 building"), "second hero needs tier 2: %s" % [reasons])
	w.spawn_building("ant_upgrade_spire", 0, H.at(20, -20))
	w.issue(Command.train(w.tick, 0, altar.id, "hero_carpenter_warlord"))
	w.issue(Command.train(w.tick, 0, altar.id, "hero_wood_ant_chemist"))
	w.step()
	check_eq(altar.production.size(), 2, "second hero at tier 2, third refused")
	check(H.events_of(w, "rejected").any(func(e) -> bool: return e["reason"] == "requires a tier 3 building"),
		"third hero needs tier 3")
	w.spawn_building("ant_beetle_pen", 0, H.at(20, 20))
	var choices := w.heroes.hero_choices(altar)
	check_eq(choices.size(), 3, "three choices")
	check(choices[2]["available"], "chemist available at tier 3: %s" % [choices[2]])
	check(not choices[0]["available"], "queen already owned")


func test_tavern_hire_once_and_revive_at_altar() -> void:
	var w := _world()
	w.spawn_building("ant_hive", 0, H.at(-30, -30))
	var altar := w.spawn_building("ant_royal_altar", 0, H.at(-30, -20))
	var tavern := w.spawn_building("neutral_tavern", -1, H.at(0, 0))
	w.issue(Command.hire(0, 0, tavern.id, "hero_stag_beetle_king"))
	w.step()
	check(H.events_of(w, "rejected").any(func(e) -> bool: return e["reason"] == "a unit of yours must stand near the tavern"),
		"needs a unit nearby")
	w.spawn_unit("ant_worker", 0, H.at(4, 0))
	w.issue(Command.hire(w.tick, 0, tavern.id, "hero_stag_beetle_king"))
	w.step()
	var ev := H.events_of(w, "hero_hired")
	check_eq(ev.size(), 1, "hired")
	var list := w.heroes.hero_list(0)
	check_eq(list.size(), 1, "listed")
	check(list[0]["mercenary"], "mercenary flag")
	check_eq(list[0]["hotkey"], "F1", "first hero is F1")
	w.issue(Command.hire(w.tick, 0, tavern.id, "hero_firefly_sage"))
	w.step()
	check(H.events_of(w, "rejected").any(func(e) -> bool: return e["reason"] == "mercenary already hired"), "one per game")
	var stag := w.get_entity(ev[0]["id"])
	w._kill(stag, -1)
	w.step()
	w.issue(Command.revive(w.tick, 0, altar.id, "hero_stag_beetle_king"))
	w.step()
	check(not H.events_of(w, "hero_revive_started").is_empty(), "mercenary revives at an own altar")


func test_hero_list_orders_by_summon() -> void:
	var w := _world()
	w.spawn_building("spider_nest", 0, H.at(-20, -20))
	w.spawn_unit("hero_mantis_assassin", 0, H.at(0, 0))
	w.spawn_unit("hero_matriarch_spider", 0, H.at(2, 0))
	var list := w.heroes.hero_list(0)
	check_eq(list.map(func(d: Dictionary) -> String: return d["hero"]),
		["hero_mantis_assassin", "hero_matriarch_spider"], "summon order")
	check_eq(list.map(func(d: Dictionary) -> String: return d["hotkey"]), ["F1", "F2"], "F keys")
	check(list[0]["allied"], "Mantis shows as allied")
