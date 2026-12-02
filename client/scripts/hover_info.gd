## What the thing under the cursor is to the player, and what that means
## for highlights, cursors and the Shift detail card. Pure functions over the
## World (headless-tested); the game calls them once per hover change, not
## per entity per frame.
extends RefCounted

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const GameData = preload("res://sim/game_data.gd")
const Fixed = preload("res://sim/fixed.gd")

enum Kind { NONE, FRIENDLY, ENEMY, NEUTRAL, RESOURCE }

## Cursor states (see cursor_for); art is drawn in cursor_art.gd.
enum Cursor { ARROW, FRIEND, ATTACK, GATHER, BUILD, MOVE, CROSSHAIR, ATTACK_CROSSHAIR, ABILITY, FORCE_ATTACK, FOLLOW }

const FRIEND_COLOR := Color("4dff5e")
const ENEMY_COLOR := Color("ff4a3a")
const RESOURCE_COLORS := {"minerals": Color("4fb3ff"), "food": Color("7ddc4a")}
## WC3 creep camp difficulty by level: green, yellow, orange, red.
const DIFFICULTY := [[2, Color("4dff5e"), "Easy"], [4, Color("ffe14a"), "Moderate"],
	[6, Color("ff9a3a"), "Hard"], [99, Color("ff3a3a"), "Deadly"]]


## `world` (optional) marks lobby allies FRIENDLY too: without it an ally
## got the red ring and the attack cursor.
static func classify(e: Entity, player: int, world: World = null) -> Kind:
	if e == null or not e.alive:
		return Kind.NONE
	if e.kind == Entity.Kind.RESOURCE:
		return Kind.RESOURCE
	if e.owner == player or (world != null and not world.is_hostile(player, e.owner)):
		return Kind.FRIENDLY
	if e.owner < 0:
		return Kind.NEUTRAL
	return Kind.ENEMY


## [colour, label] for a creep camp level.
static func difficulty(level: int) -> Array:
	for d: Array in DIFFICULTY:
		if level <= d[0]:
			return [d[1], d[2]]
	return [DIFFICULTY[-1][1], DIFFICULTY[-1][2]]


## Ring / outline colour for a hovered entity.
static func color_for(kind: Kind, e: Entity, creep_level := 0) -> Color:
	match kind:
		Kind.FRIENDLY:
			return FRIEND_COLOR
		Kind.ENEMY:
			return ENEMY_COLOR
		Kind.NEUTRAL:
			return difficulty(maxi(creep_level, 1))[0]
		Kind.RESOURCE:
			return RESOURCE_COLORS.get(e.resource_kind, Color.WHITE)
	return Color.WHITE


## The cursor for a context:
##   kind         what is under the cursor (Kind)
##   units        own units selected (they take orders)
##   workers      own workers among them
##   can_attack   some selected unit can attack the hovered thing
##   own_site     the hovered thing is the player's unfinished building
##   targeting    "" | "attack" | "move" | "gather" | "mutate" (card targeting)
##   ability      an ability is armed
##   placing      a building ghost is out
static func cursor_for(kind: Kind, units: bool, workers: bool, can_attack: bool, own_site: bool,
		targeting: String, ability: bool, placing: bool) -> Cursor:
	if ability:
		return Cursor.ABILITY
	if placing:
		return Cursor.ARROW
	if targeting == "attack":
		# Red over something hostile; over your own a force attack (broken
		# chain badge, order_actions.gd); the ground is an attack-move.
		if kind == Kind.FRIENDLY:
			return Cursor.FORCE_ATTACK
		return Cursor.ATTACK_CROSSHAIR if kind == Kind.ENEMY or kind == Kind.NEUTRAL else Cursor.CROSSHAIR
	if targeting == "follow":
		return Cursor.FOLLOW
	if not targeting.is_empty():
		return Cursor.CROSSHAIR
	if not units:
		return Cursor.FRIEND if kind == Kind.FRIENDLY else Cursor.ARROW
	match kind:
		Kind.ENEMY, Kind.NEUTRAL:
			return Cursor.ATTACK if can_attack else Cursor.ARROW
		Kind.RESOURCE:
			return Cursor.GATHER if workers else Cursor.MOVE
		Kind.FRIENDLY:
			return Cursor.BUILD if own_site and workers else Cursor.FRIEND
	return Cursor.MOVE


## Lines for the Shift detail card. Friendly: HP/mana, current order,
## production queue, cargo. Others: HP, armor, damage and attack type,
## range, current target, level.
static func detail_lines(world: World, e: Entity, player: int, creep_level := 0) -> PackedStringArray:
	var out := PackedStringArray()
	if e == null:
		return out
	var kind := classify(e, player, world)
	if e.kind == Entity.Kind.RESOURCE:
		return out
	var is_unit := e.is_unit()
	# Evolved units go by their element name ("Fire Soldier Ant"): scouting.
	var name: String = world.evolution.display_name(e) if is_unit else world.data.buildings[e.type_id].name
	var rec = world.heroes.record_of(e) if is_unit else null
	var title := name
	if rec != null:
		title += "  ·  Level %d" % rec.level
	elif kind == Kind.NEUTRAL and creep_level > 0:
		title += "  ·  Level %d creep (%s)" % [creep_level, difficulty(creep_level)[1]]
	out.append(title)
	var max_hp: int = world.max_hp(e)
	var line := "HP %d / %d" % [e.hp, max_hp]
	var max_mana: int = world.abilities.max_mana(e) if is_unit else 0
	if max_mana > 0:
		line += "   Mana %d / %d" % [world.abilities.mana(e), max_mana]
	out.append(line)
	out.append_array(preload("ui/building_notes.gd").hover_lines(world, e, kind == Kind.FRIENDLY))
	if is_unit:
		# Same numbers as the centre panel (stat_lines.gd).
		var lines: PackedStringArray = preload("ui/stat_lines.gd").lines(preload("ui/stat_lines.gd").unit_stats(world, e))
		out.append_array(lines)
		var scout: Dictionary = preload("ui/evolution_logic.gd").scout_aspect(world, e.id)
		if not scout.is_empty():
			var vs := preload("ui/evolution_logic.gd").matchup_lines(world.data, world.evolution.element_of(e))
			out.append("Element: %s%s" % [scout["name"], ("  (" + "; ".join(vs) + ")") if not vs.is_empty() else ""])
	if is_unit and e.encircled:
		out.append(preload("surround_orders.gd").hint(world, e))
	if kind == Kind.FRIENDLY:
		out.append("Doing: " + order_text(world, e))
		if e.carry_amount > 0:
			out.append("Carrying %d %s" % [e.carry_amount, e.carry_resource])
		if not e.production.is_empty():
			var names := PackedStringArray()
			for u: String in e.production:
				names.append(world.data.units[u].name)
			out.append("Training: " + ", ".join(names))
	else:
		var t := world.get_entity(e.attack_target)
		if t != null:
			var tname: String = world.data.units[t.type_id].name if t.is_unit() else world.data.buildings.get(t.type_id, null).name
			out.append("Attacking: " + tname)
	return out


static func order_text(_world: World, e: Entity) -> String:
	match e.order:
		Entity.Order.MOVE:
			return "moving"
		Entity.Order.GATHER:
			return "gathering"
		Entity.Order.BUILD:
			return "building"
		Entity.Order.ATTACK, Entity.Order.ATTACK_MOVE:
			return "attacking"
		Entity.Order.MUTATE:
			return "mutating"
		Entity.Order.HOLD:
			return "holding position"
		Entity.Order.SURROUND:
			return "surrounding"
		Entity.Order.HOLD_RING:
			return "holding the ring"
		Entity.Order.IDLE:
			return "idle"
	return "busy"


## Attack range and sight (acquire) range in world units, for Shift range
## rings; 0 when it has none. Buildings with a weapon (towers) count.
static func ranges(world: World, e: Entity) -> Vector2:
	var ad = world.data.attack_def(e.type_id)
	if ad == null:
		return Vector2.ZERO
	var reach := Fixed.to_float(ad.attack_range + e.radius) if ad.attack_damage > 0 else 0.0
	var sight := Fixed.to_float(ad.acquire_range) if "acquire_range" in ad else 0.0
	return Vector2(reach, sight)


## Longest reach of a healing ability (world units), or 0: Shift shows it
## for own healers.
static func heal_range(world: World, e: Entity) -> float:
	if e == null or not e.is_unit():
		return 0.0
	var best := 0
	for ab in world.abilities.abilities_of(e):
		var a: GameData.AbilityDef = world.data.abilities.get(ab)
		if a == null:
			continue
		for f in a.effects:
			if f.type == "heal":
				best = maxi(best, a.range + e.radius)
	return Fixed.to_float(best)
