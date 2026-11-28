## Unit class badge: a small diamond in an icon's top-right corner, red for
## melee, green for ranged, blue for magic. One rule for every widget that
## shows a unit (selection grid, command card, evolve panel, tech map, hero
## column, portrait), so the colour never disagrees between them.
##
## Priority: data `combat_class` override, then the caster rule (heroes by
## primary INT; others by a caster/healer/support tag or a mana-costing
## targeted spell), then the attack kind. Workers without a role are melee.
extends RefCounted

const GameData = preload("res://sim/game_data.gd")

const COLORS := {"melee": Color("e0402f"), "ranged": Color("4fd64a"), "magic": Color("3f8cff")}
const LEGEND := "Red diamond melee, green ranged, blue magic"
const CASTER_TAGS: Array[String] = ["caster", "healer", "support"]
const CLASSES: Array[String] = ["melee", "ranged", "magic"]


## "melee" / "ranged" / "magic", or "" when `type_id` is not a unit.
static func classify(data: GameData, type_id: String) -> String:
	if data == null or not data.units.has(type_id):
		return ""
	var d: GameData.UnitDef = data.units[type_id]
	if d.combat_class in CLASSES:
		return d.combat_class
	if _is_caster(data, d):
		return "magic"
	return "ranged" if d.attack_kind == GameData.ATTACK_RANGED else "melee"


static func _is_caster(data: GameData, d: GameData.UnitDef) -> bool:
	var hero = data.heroes.get(d.id)
	if hero != null:
		# Every hero has mana spells; only the INT ones are casters.
		return hero.get("primary") == "int"
	for t in CASTER_TAGS:
		if d.has_tag(t):
			return true
	if d.has_tag(GameData.TAG_WORKER):
		return false
	for ab_id in d.abilities:
		var a: GameData.AbilityDef = data.abilities.get(ab_id)
		if a != null and a.kind == "target" and a.mana > 0:
			return true
	return false


## Unit a command-card action produces: train (unit id) or a mutation.
static func for_action(data: GameData, action: String, arg: String) -> String:
	if action == "train":
		return classify(data, arg)
	if action in ["mutate", "building_mutate"]:
		var id := arg.get_slice("@", 0)  # "mutation@aspect" on the Evolve page
		return classify(data, data.mutations[id].to_unit) if data.mutations.has(id) else classify(data, id)
	return ""


## Draws the diamond with its top-right point inset by `inset` from the
## corner of `rect` (local to `ci`). No-op for "".
static func draw(ci: CanvasItem, rect: Rect2, cls: String, half: float = 5.0, inset: float = 2.0) -> void:
	if not COLORS.has(cls):
		return
	var c := Vector2(rect.end.x - inset - half, rect.position.y + inset + half)
	var pts := PackedVector2Array([c + Vector2(0, -half), c + Vector2(half, 0), c + Vector2(0, half),
		c + Vector2(-half, 0)])
	var outline := PackedVector2Array([c + Vector2(0, -half - 1.5), c + Vector2(half + 1.5, 0),
		c + Vector2(0, half + 1.5), c + Vector2(-half - 1.5, 0)])
	ci.draw_colored_polygon(outline, Color(0, 0, 0, 0.85))
	ci.draw_colored_polygon(pts, COLORS[cls])
	ci.draw_line(c + Vector2(-half * 0.5, -half * 0.5), c + Vector2(0, -half), Color(1, 1, 1, 0.45), 1.0)
