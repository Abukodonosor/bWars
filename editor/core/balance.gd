## Balance numbers for the data editor's live preview. Formulas follow
## docs/BALANCE_NOTES.md so the editor and the notes always agree:
##   DPS = dmg / cooldown, eHP = hp * (1 + 0.06 * armor),
##   a mutated unit's real cost = its source unit's real cost + the mutation,
##   power = DPS * eHP / cost^2 (crude Lanchester score, x100 for display).
extends RefCounted

const ARMOR_FACTOR := 0.06
## Guards recursion against mutation cycles (A -> B -> A).
const MAX_CHAIN := 8


## Metrics for a unit (or hero at level 1) record from a DataRepo.
static func unit_metrics(repo, unit_id: String, override_data: Dictionary = {}) -> Dictionary:
	var d: Dictionary = override_data if not override_data.is_empty() else repo.get_data("unit", unit_id)
	var stats := d
	if d.has("base_stats"):
		stats = d["base_stats"]
	var attack: Dictionary = stats.get("attack", {})
	var dmg := float(attack.get("dmg", 0.0))
	var cooldown := float(attack.get("cooldown", 0.0))
	var dps := dmg / cooldown if cooldown > 0.0 else 0.0
	var hp := float(stats.get("hp", 0))
	var armor := float(stats.get("armor", 0.0))
	var ehp := hp * (1.0 + ARMOR_FACTOR * armor)
	var real := real_cost(repo, unit_id, d)
	var total := 0.0
	for k: String in real["cost"]:
		total += float(real["cost"][k])
	return {
		"dps": dps, "hp": hp, "ehp": ehp, "armor": armor, "cost": real["cost"], "total_cost": total,
		"time": real["time"], "path": real["path"],
		"hp_per_cost": hp / total if total > 0.0 else 0.0,
		"dps_per_100": dps / total * 100.0 if total > 0.0 else 0.0,
		"power": dps * ehp / (total * total) * 100.0 if total > 0.0 else 0.0,
		"range": float(attack.get("range", 0.0)),
		"speed": float(stats.get("speed", 0.0)),
	}


## What a unit really costs to field: trained units pay their own cost; mutated
## units (reached by a mutation) pay the source unit plus the mutation.
## The cheapest mutation path wins when several lead to the same unit.
static func real_cost(repo, unit_id: String, d: Dictionary = {}, depth: int = 0) -> Dictionary:
	if d.is_empty():
		d = repo.get_data("unit", unit_id)
	var own: Dictionary = d.get("cost", {})
	var best := {"cost": own.duplicate(), "time": float(d.get("build_time", 0.0)), "path": [unit_id]}
	if depth >= MAX_CHAIN:
		return best
	var best_total := INF
	for mid: String in repo.ids("mutation"):
		var m: Dictionary = repo.get_data("mutation", mid)
		if m.get("to_unit") != unit_id or str(m.get("from_unit", "")) == unit_id:
			continue
		var src := real_cost(repo, str(m.get("from_unit", "")), {}, depth + 1)
		var cost: Dictionary = src["cost"].duplicate()
		for k: String in m.get("cost", {}):
			cost[k] = int(cost.get(k, 0)) + int(m["cost"][k])
		var total := 0.0
		for k: String in cost:
			total += float(cost[k])
		if total < best_total:
			best_total = total
			var path: Array = src["path"].duplicate()
			path.append(m.get("building", "?"))
			path.append(unit_id)
			best = {"cost": cost, "time": float(src["time"]) + float(m.get("time", 0.0)), "path": path}
	return best


static func fmt(v: float, decimals: int = 1) -> String:
	return String.num(v, decimals) if absf(v - roundf(v)) > 0.0001 else str(int(roundf(v)))
