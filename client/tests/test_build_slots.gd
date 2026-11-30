## Same on every race (build_slots.gd, docs/BUILD_SLOTS.md), on the real
## data for every playable race and species:
##  * Build pages: supply, economy, altar, base, tower, wall, healer, first
##    mutation building, mutation tower and upgrade spire land in their
##    canonical slot with their canonical key; nothing overflows; every
##    buildable building is on exactly one slot; keys are unique per page and
##    never Esc, Tab or X (X aliases Stop).
##  * Worker card and main-base card: the common orders (move, stop, attack,
##    gather, build; train worker, base upgrade, heroes, rally) sit in the
##    same slot on the same key for every race.
extends "res://sim/tests/test_case.gd"

const DataLoader = preload("res://sim/data_loader.gd")
const World = preload("res://sim/world.gd")
const Fixed = preload("res://sim/fixed.gd")
const GameData = preload("res://sim/game_data.gd")
const BuildSlots = preload("res://scripts/ui/build_slots.gd")
const CommandCard = preload("res://scripts/ui/command_card.gd")

## Kinds every race must fill (the rest are optional per race).
## "base" is checked wherever a race can build one (termite workers cannot).
const REQUIRED := ["supply", "economy", "altar", "tower", "mutation_main", "upgrade"]

static var _cache = null


static func _data():
	if _cache == null:
		_cache = DataLoader.load_dir(DataLoader.default_data_dir())
	return _cache


## [faction, species, builder unit] for every race and each of its species.
static func _races(d) -> Array:
	var out: Array = []
	var ids: Array = d.units.keys()
	ids.sort()
	var seen := {}
	for u: String in ids:
		var f: String = d.units[u].faction
		if seen.has(f) or d.heroes.has(u) or d.buildable_by(u).is_empty():
			continue
		seen[f] = true
		out.append([f, "", u])
		for sp: String in d.species:
			if str(d.species[sp]) == f:
				out.append([f, sp, u])
	return out


func test_canonical_slots_on_every_race() -> void:
	var d = _data()
	var races := _races(d)
	check(races.size() >= 7, "every playable race found (%d)" % races.size())
	for r: Array in races:
		var label := "%s%s" % [r[0], "/" + r[1] if not r[1].is_empty() else ""]
		var all: Array[GameData.BuildingDef] = d.buildable_by(r[2], r[1])
		var plan := BuildSlots.layout(all)
		check(plan["overflow"].is_empty(), "%s: every building has a slot (overflow %s)" % [label, plan["overflow"]])
		var placed := {}
		for p in BuildSlots.PAGES:
			var keys := {}
			for i in BuildSlots.PER_PAGE:
				var b: GameData.BuildingDef = plan["pages"][p][i]
				if b == null:
					continue
				check(not placed.has(b.id), "%s: %s placed once" % [label, b.id])
				placed[b.id] = true
				check(BuildSlots.page_of(b) == p, "%s: %s on its page" % [label, b.id])
				var k: String = plan["keys"][b.id]
				check(not k.is_empty() and not keys.has(k) and not BuildSlots.NEVER.has(k),
					"%s page %d: %s key '%s' unique and allowed" % [label, p, b.id, k])
				keys[k] = true
		check(placed.size() == all.size(), "%s: all %d buildings shown (%d)" % [label, all.size(), placed.size()])
		for c: Array in BuildSlots.CANON:
			var b: GameData.BuildingDef = plan["pages"][c[1]][c[2]]
			if REQUIRED.has(c[0]) or BuildSlots.pick(c[0], all, {}) != null:
				check(b != null and plan["kind"].get(b.id, "") == c[0], "%s: %s in slot %d of page %d" % [label, c[0], c[2], c[1]])
			if b != null and plan["kind"].get(b.id, "") == c[0]:
				check_eq(plan["keys"][b.id], c[3], "%s: %s on key %s" % [label, c[0], c[3]])
		var tower = BuildSlots.pick("mutation_tower", all, {})
		if tower != null:
			check(plan["pages"][1][1] == tower, "%s: mutation tower in Advanced slot 1" % label)


## Common actions: same slot and key on the worker's card and the main
## base's card of every race.
func test_common_orders_same_on_every_race() -> void:
	var d = _data()
	var want := {}
	for r: Array in _races(d):
		if not r[1].is_empty():
			continue
		var w := World.new(d, 1, 2)
		var card := CommandCard.new()
		card._ready()
		card.world = w
		card.species = ""
		w.players[0]["food"] = 9999
		w.players[0]["minerals"] = 9999
		var worker = w.spawn_unit(r[2], 0, Vector2i(0, 0))
		var base_id := ""
		for id: String in d.buildings:
			var bd: GameData.BuildingDef = d.buildings[id]
			# The first main base: not upgraded from another main base (termites
			# grow theirs from the Clay Chamber, a supply house).
			var from: GameData.BuildingDef = d.buildings.get(bd.upgrades_from)
			if bd.faction == r[0] and bd.is_main_base and (from == null or not from.is_main_base):
				base_id = id
		check(not base_id.is_empty(), "%s has a main base" % r[0])
		var base = w.spawn_building(base_id, 0, Vector2i(Fixed.from_float(10), Fixed.from_float(10)))
		for pair in [["worker", worker.id], ["base", base.id]]:
			card.selected = [pair[1]] as Array[int]
			card.active = [pair[1]] as Array[int]
			card.show_main_page()
			for b in card.get_children():
				if not b.visible or b.action.is_empty():
					continue
				var common := ["move", "stop", "attack", "gather", "build_page", "base_upgrade", "hero_page", "rally"]
				var act: String = b.action
				if b.action == "train" and d.units.has(b.arg) and d.units[b.arg].has_tag(GameData.TAG_WORKER):
					act = "train_worker"
				if not common.has(act) and act != "train_worker":
					continue
				var at := "%s:%s" % [b.name, b.hotkey]
				var k := "%s %s" % [pair[0], act]
				if want.has(k):
					check_eq(at, want[k][0], "%s: %s same slot and key as %s" % [r[0], k, want[k][1]])
				else:
					want[k] = [at, r[0]]
		card.free()
	for k in ["worker move", "worker stop", "worker attack", "worker gather", "worker build_page",
			"base train_worker", "base rally"]:
		check(want.has(k), "%s seen on the cards" % k)
