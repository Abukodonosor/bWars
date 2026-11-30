## Bot: rebuild the main base once it is lost (win rule base_loss_*,
## sim/win_conditions.gd). Highest build priority: without a main base the
## bot is defeated after rules.baseless_seconds. The new T1 hall goes where
## the start base stood (placement searches rings around it), with the
## hall's required crew plus one. Units are never hidden or held back: they
## do not keep a player alive, so the army carries on as usual.
extends RefCounted

const GameData = preload("../game_data.gd")
const MainBase = preload("../main_base.gd")


## Below this HP percent on its last main base the bot starts saving the
## hall's cost: once the base (its only drop-off) is gone, income stops and
## a bot without that money in the bank could never rebuild.
const SAVE_BELOW_HP_PCT := 50


## True when the rebuild took this think (ordered, or saving up for it).
static func run(eco) -> bool:
	var bot = eco.bot
	var w = bot.world
	if MainBase.has_base_or_site(w, bot.player):
		_save_if_threatened(bot)
		return false
	var hall := MainBase.t1_hall(w, bot.faction)
	if hall.is_empty() or eco.owned(hall) > 0:
		return false
	var def: GameData.BuildingDef = w.data.buildings[hall]
	if not bot.can_afford(def.cost, true):
		bot.soft_reserve = def.cost.duplicate()
		return true
	if bot.budget() <= 0:
		return true
	var pos: Variant = eco.placement.find(w, bot.player, hall, bot.start, bot.start, eco.base_nodes(), eco._planned())
	if pos == null:
		return false
	var workers: Array = eco.pick_workers(def.workers_required + 1, pos)
	if workers.size() < def.workers_required:
		return false
	return bot.build(workers, hall, pos)


## The last main base is badly hurt: keep its rebuild cost aside (production
## leaves the soft reserve alone; this think's build steps may still use it).
static func _save_if_threatened(bot) -> void:
	var w = bot.world
	var last = null
	for e in w.entities():
		if e.owner == bot.player and MainBase.counts(w, e):
			if last != null:
				return
			last = e
	if last != null and last.hp * 100 < w.max_hp(last) * SAVE_BELOW_HP_PCT:
		var hall := MainBase.t1_hall(w, bot.faction)
		if not hall.is_empty():
			bot.soft_reserve = (w.data.buildings[hall].cost as Dictionary).duplicate()
