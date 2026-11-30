## Per-player match stats for the end screen, counted on the client from sim
## events (it only reads the World): units trained, killed and lost,
## buildings built and destroyed, hero levels, mutations, resources
## gathered, the largest army (sampled once a second) and expansions
## (tier-1 base halls built during the match; base upgrades do not count).
extends RefCounted

const Entity = preload("res://sim/entity.gd")
const World = preload("res://sim/world.gd")

## [key, column label] in display order.
const COLUMNS := [["trained", "Trained"], ["killed", "Killed"], ["lost", "Lost"],
	["built", "Built"], ["razed", "Destroyed"], ["hero_levels", "Hero lv"],
	["mutations", "Mutations"], ["gathered", "Gathered"], ["army", "Largest army"],
	["expansions", "Expansions"]]

## player -> {key: int}
var per: Dictionary = {}


func row(p: int) -> Dictionary:
	if not per.has(p):
		var r := {}
		for c: Array in COLUMNS:
			r[c[0]] = 0
		per[p] = r
	return per[p]


func _add(p: int, key: String, n: int = 1) -> void:
	if p >= 0:
		row(p)[key] += n


## Owner of the entity `id` if it is still around (killers may die the same tick).
static func _owner_of(world, id: int) -> int:
	var e = world.get_entity(id) if id >= 0 else null
	return e.owner if e != null else -1


func on_events(world, events: Array) -> void:
	for ev: Dictionary in events:
		match str(ev.get("type", "")):
			"trained":
				_add(int(ev["player"]), "trained")
			"died":
				var owner := int(ev["owner"])
				var unit := int(ev["kind"]) == Entity.Kind.UNIT
				var building := int(ev["kind"]) == Entity.Kind.BUILDING
				if unit:
					_add(owner, "lost")
				var killer := _owner_of(world, int(ev.get("killer", -1)))
				if killer >= 0 and killer != owner and owner >= 0 and (unit or building):
					_add(killer, "killed" if unit else "razed")
			"construction_finished":
				var p := int(ev["player"])
				_add(p, "built")
				var b = world.data.buildings.get(ev["building"])
				if b != null and int(b.base_tier) == 1:
					_add(p, "expansions")
			"hero_level_up":
				_add(int(ev.get("player", -1)), "hero_levels")
			"mutated":
				_add(_owner_of(world, int(ev["to_id"])), "mutations")
			"deposited":
				_add(int(ev["player"]), "gathered", int(ev["amount"]))
	if world.tick % World.TICK_RATE == 0:
		_sample_army(world)


func _sample_army(world) -> void:
	var counts := {}
	for e: Entity in world.entities():
		if e.alive and e.kind == Entity.Kind.UNIT and e.owner >= 0:
			counts[e.owner] = int(counts.get(e.owner, 0)) + 1
	for p: int in counts:
		var r := row(p)
		r["army"] = maxi(int(r["army"]), int(counts[p]))
