## Bot expansion on maps with expansion sites (docs/BOT.md "Expansion and
## aggression"): the map's sites become the bot's expansion list, a colony is
## due on a clock (first one about 2:45 on Normal, standing by 3-4 min, then one every two minutes),
## and the colony anchor (the race's feeder) goes into the site ring. Static
## helpers; economy.gd and economy_workers.gd call them. Maps without sites
## keep the old node-cluster expansions.
extends RefCounted

const Fixed = preload("../fixed.gd")
const GameData = preload("../game_data.gd")
const Entity = preload("../entity.gd")
const ExpansionSites = preload("../expansion_sites.gd")
const MainBase = preload("../main_base.gd")

## Seconds of game time before the first colony at 100 % economy (Normal).
const FIRST_COLONY_S := 165
## Seconds between further colonies.
const COLONY_EVERY_S := 120
const MAX_COLONIES := 8
## Nodes this far beyond a site's ring belong to it.
const PATCH := 8 * Fixed.SCALE
## Rings (world units) tried around a site centre for the anchor.
const ANCHOR_RINGS := [2, 3, 4, 5]


static func has_sites(bot) -> bool:
	return not bot.world.expansion.sites.is_empty()


## The map's sites minus every main base, as economy expansions
## ({"pos", "nodes", "d", "richness"}), nearest to the bot's start first.
static func sites_as_expansions(bot) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s: Dictionary in bot.world.expansion.sites:
		if int(s["player"]) >= 0:
			continue
		var nodes: Array = []
		for e: Entity in bot.world.entities():
			if e.alive and e.kind == Entity.Kind.RESOURCE and Fixed.dist(e.position, s["pos"]) <= int(s["radius"]) + PATCH:
				nodes.append(e.id)
		out.append({"pos": s["pos"], "nodes": nodes, "d": Fixed.dist(s["pos"], bot.start), "richness": s["richness"]})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["d"] < b["d"] or (a["d"] == b["d"] and a["pos"].x < b["pos"].x))
	return out


## Sites holding one of the bot's drop-offs (finished or not), main included.
static func colonies(bot) -> int:
	if not has_sites(bot):
		return 0
	var held := {}
	for b: Entity in bot.snap.buildings:
		if (bot.world.data.buildings[b.type_id] as GameData.BuildingDef).is_dropoff():
			var i: int = bot.world.expansion.site_at(b.position)
			if i >= 0:
				held[i] = true
	return held.size()


## Whether the clock (or a big economy, or a main running dry) says expand now.
static func due(bot, early: bool) -> bool:
	var n := colonies(bot)
	if n >= MAX_COLONIES:
		return false
	var first := FIRST_COLONY_S * 100 / maxi(50, int(bot.difficulty["economy_percent"]))
	var s: int = bot.seconds()
	if s < first:
		return early and n < 2
	return n < 2 + (s - first) / COLONY_EVERY_S or early


## The building that founds a colony for this bot (its feeder), else the hall.
static func anchor_type(bot, feeder: String, hall: String) -> String:
	# Without sites a new hall founds the colony, unless the match forbids a
	# second main base (sim/main_base.gd): then the feeder does.
	var hall_ok: bool = MainBase.build_error(bot.world, bot.player, hall).is_empty()
	if (has_sites(bot) or not hall_ok) and not feeder.is_empty() and ExpansionSites.is_anchor(bot.world.data.buildings[feeder]):
		return feeder
	return hall


## Seconds a regrouped army waits in rally before the next wave goes anyway.
const WAVE_GAP_S := 40


## Pressure: a wave is due when the army has rallied WAVE_GAP_S with enough
## supply, even below the attack ratio (retreat, regroup, re-attack).
static func wave_due(bot, rally_since: int, supply: int) -> bool:
	return has_sites(bot) and supply >= int(bot.personality["min_attack_supply"]) \
		and bot.world.tick - rally_since >= WAVE_GAP_S * Fixed.TICK_RATE


## The nearest known enemy colony (a drop-off away from the enemy start), or null.
static func enemy_colony(bot, from: Vector2i) -> Variant:
	if not has_sites(bot):
		return null
	for rec: Dictionary in bot.perception.known_buildings_by_distance(from):
		var def: GameData.BuildingDef = bot.world.data.buildings.get(rec["type"])
		if def != null and def.is_dropoff() and int(rec["owner"]) >= 0 and int(rec["owner"]) != bot.player \
				and Fixed.dist(rec["pos"], bot.enemy_start) > 24 * Fixed.SCALE:
			return rec["pos"]
	return null
