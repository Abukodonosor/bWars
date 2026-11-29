## Text and colour for spell buttons (ability_bar.gd): the tooltip, the
## initials on the gem, and the colour by what the ability does.
extends RefCounted

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const GameData = preload("res://sim/game_data.gd")
const AbilityOrders = preload("res://scripts/ability_orders.gd")


static func tooltip(world: World, u: Entity, a: GameData.AbilityDef, lvl: int, rec) -> String:
	var lines: Array[String] = ["%s%s" % [a.name, "  (rank %d/%d)" % [lvl, a.max_level] if a.max_level > 1 else ""]]
	var kind: String = "Passive aura" if a.is_aura() else ("Passive" if a.is_passive() else
		("Toggle" if a.toggle else {"unit": "Target unit", "point": "Target area" if a.radius > 0 else "Target point",
		"self": "No target"}.get(a.target, "")))
	lines.append(kind + ("  ·  Ultimate" if a.ultimate else ""))
	if not a.description.is_empty():
		lines.append(a.description)
	if not a.tooltip.is_empty():
		lines.append(a.tooltip)
	var nums: Array[String] = []
	var r := maxi(lvl, 1)
	if a.mana_at(r) > 0:
		nums.append("Mana %d" % a.mana_at(r))
	if not a.cost.is_empty():
		for k: String in a.cost:
			nums.append("%d %s" % [a.cost[k], k])
	if a.cooldown_at(r) > 0:
		nums.append("Cooldown %.0fs" % (a.cooldown_at(r) / float(World.TICK_RATE)))
	if a.range > 0:
		nums.append("Range %.1f" % (a.range / 1000.0))
	if a.radius > 0:
		nums.append("Radius %.1f" % (a.radius / 1000.0))
	if a.cast_ticks > 0:
		nums.append("Cast %.1fs" % (a.cast_ticks / float(World.TICK_RATE)))
	if a.channel_ticks > 0:
		nums.append("Channel %.0fs" % (a.channel_ticks / float(World.TICK_RATE)))
	if not nums.is_empty():
		lines.append("  ".join(nums))
	if a.autocast:
		lines.append("Right-click: toggle autocast")
	if rec != null and lvl <= 0:
		lines.append("Not learned (Ctrl+%s or + to learn)" % AbilityOrders.hotkey_for(world, u, a.id))
	return "\n".join(lines)


## Group line added to a cast button's tooltip: who casts it.
static func group_line(ready: int, total: int) -> String:
	if total <= 1:
		return ""
	return "\n%d of %d ready: the closest ready one casts it; autocast toggles them all." % [ready, total]


static func initials(name: String) -> String:
	var out := ""
	for w in name.split(" ", false):
		out += w[0]
	return out.substr(0, 2).to_upper()


## Colour by what the ability does, so the bar reads at a glance.
static func color_for(a: GameData.AbilityDef) -> Color:
	var types: Array[String] = []
	for f in a.effects:
		types.append(f.type)
	if a.ultimate:
		return Color("c86bff")
	if "spawn_eggs" in types or "summon" in types:
		return Color("e8c63a")
	if "heal" in types:
		return Color("6fe07a")
	if a.is_aura():
		return Color("ffb04a")
	if "stun" in types or "root" in types:
		return Color("8fb7ff")
	if "damage" in types or "dot" in types:
		return Color("ff6a4a")
	return Color("d9c7a0")
