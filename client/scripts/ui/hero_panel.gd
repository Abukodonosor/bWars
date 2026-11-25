## WC3-style hero portraits, top-left: one card per hero of the local player
## with level, HP, mana and XP bars and an unspent skill-point badge. A dead
## hero's card turns grey and offers the revive (cost and time from data);
## while reviving it counts down. Click selects the hero, double-click also
## centres the camera; F1 does the same from the keyboard (game.gd).
extends VBoxContainer

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const GameData = preload("res://sim/game_data.gd")
const CommandCard = preload("command_card.gd")

## Alive hero clicked: its entity id; `focus` on double-click.
signal hero_selected(id: int, focus: bool)
signal revive_requested(hero_type: String)

const CARD_SIZE := Vector2(250, 100)
## WC3 avatar column: a portrait with a golden ring, level, "+" badge and
## HP / mana bars under it.
const AVATAR_SIZE := Vector2(66, 88)

var world: World
var local_player := 0
## Entity ids currently selected (their card gets a highlight).
var selected: Array[int] = []
## Avatar style (left-edge column) instead of the wide cards.
var compact := false

var _cards: Array[HeroCard] = []


class HeroCard extends Control:
	var panel  # owner HeroPanel
	var index := 0
	var _flash := 0.0

	func _ready() -> void:
		custom_minimum_size = AVATAR_SIZE if panel.compact else CARD_SIZE
		mouse_filter = Control.MOUSE_FILTER_STOP
		tooltip_text = " "

	func _make_custom_tooltip(_for_text: String) -> Object:
		var info: Dictionary = panel.card_info(index)
		if info.is_empty():
			return null
		var lines: Array = []
		if info["dead"]:
			lines = [info["status"], info.get("hint", "")]
		else:
			lines = ["HP %s   Mana %s" % [info["hp_text"], info["mana_text"]], info["xp_text"]]
			if not info["attrs"].is_empty():
				lines.append("   ".join(info["attrs"].map(func(a: Array) -> String: return "%s %d%s" % [a[0], a[1], "*" if a[2] else ""])))
			if info["points"] > 0:
				lines.append("%d skill point%s to spend (L on the card)" % [info["points"], "" if info["points"] == 1 else "s"])
			lines.append("Click: select   Double-click: centre camera")
		return preload("tooltip.gd").build({"title": "%s  ·  Level %d" % [info["name"], info["level"]],
			"key": "F%d" % (index + 1), "lines": lines})

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			panel._on_card_clicked(index, event.double_click)
			accept_event()

	func flash() -> void:
		_flash = 1.0

	func _process(delta: float) -> void:
		_flash = maxf(0.0, _flash - delta * 0.8)
		queue_redraw()

	func _draw() -> void:
		var info: Dictionary = panel.card_info(index)
		if info.is_empty():
			return
		if panel.compact:
			_draw_avatar(info)
			return
		var font := get_theme_default_font()
		var dead: bool = info["dead"]
		var bg := Color(0.07, 0.05, 0.03, 0.88)
		draw_rect(Rect2(Vector2.ZERO, size), bg)
		var frame := Color("e8a33a") if info["selected"] else Color("8a5c21")
		if _flash > 0.0:
			frame = frame.lerp(Color("fff2a8"), _flash)
		draw_rect(Rect2(Vector2.ONE, size - Vector2.ONE * 2), frame, false, 2.0 + _flash * 2.0)
		# Portrait: a team-coloured disc with the hero's initials.
		var pc := Vector2(35, 35)
		var team: Color = info["color"]
		draw_circle(pc, 27.0, Color(0, 0, 0, 0.5))
		draw_circle(pc, 25.0, team.darkened(0.55) if not dead else Color(0.2, 0.2, 0.2))
		draw_arc(pc, 25.0, 0, TAU, 40, team if not dead else Color(0.4, 0.4, 0.4), 2.5, true)
		draw_string(font, pc + Vector2(-25, 7), info["initials"], HORIZONTAL_ALIGNMENT_CENTER, 50, 20,
			Color("f2dcae") if not dead else Color(0.55, 0.55, 0.55))
		# Level badge.
		draw_circle(pc + Vector2(19, 19), 10.0, Color("2a1a08"))
		draw_arc(pc + Vector2(19, 19), 10.0, 0, TAU, 20, Color("e8a33a"), 1.5, true)
		draw_string(font, pc + Vector2(9, 24), str(info["level"]), HORIZONTAL_ALIGNMENT_CENTER, 20, 12, Color("ffd34a"))
		var x := 70.0
		var w := size.x - x - 8
		draw_string(font, Vector2(x, 17), info["name"], HORIZONTAL_ALIGNMENT_LEFT, w - 50, 14,
			Color("f2dcae") if not dead else Color(0.6, 0.6, 0.6))
		if info["points"] > 0 and not dead:
			var pulse := 0.6 + 0.4 * absf(sin(Time.get_ticks_msec() / 260.0))
			var badge := "+%d" % info["points"]
			draw_rect(Rect2(size.x - 40, 5, 32, 16), Color(0.45, 0.3, 0.0, pulse))
			draw_string(font, Vector2(size.x - 40, 18), badge, HORIZONTAL_ALIGNMENT_CENTER, 32, 13, Color("ffe68a"))
		if dead:
			draw_string(font, Vector2(x, 40), info["status"], HORIZONTAL_ALIGNMENT_LEFT, w, 13, Color("e8473a"))
			if info["revive_frac"] >= 0.0:
				_bar(Rect2(x, 50, w, 7), info["revive_frac"], Color("e8a33a"))
			else:
				draw_string(font, Vector2(x, 60), info["hint"], HORIZONTAL_ALIGNMENT_LEFT, w, 11, Color("b89a6a"))
			return
		_bar(Rect2(x, 25, w, 9), info["hp_frac"], Color("4fd64a"))
		draw_string(font, Vector2(x, 33), info["hp_text"], HORIZONTAL_ALIGNMENT_CENTER, w, 10, Color(1, 1, 1, 0.9))
		_bar(Rect2(x, 38, w, 9), info["mana_frac"], Color("4a8cff"))
		draw_string(font, Vector2(x, 46), info["mana_text"], HORIZONTAL_ALIGNMENT_CENTER, w, 10, Color(1, 1, 1, 0.9))
		_bar(Rect2(x, 52, w, 5), info["xp_frac"], Color("c89a2a"))
		draw_string(font, Vector2(x, 67), info["xp_text"], HORIZONTAL_ALIGNMENT_LEFT, w, 10, Color("b89a6a"))
		# Attributes, primary in gold (WC3 shows it the same way).
		var ax := 8.0
		for attr: Array in info["attrs"]:
			var text := "%s %d" % [attr[0], attr[1]]
			draw_string(font, Vector2(ax, 81), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
				Color("ffd34a") if attr[2] else Color("d8c8a0"))
			ax += font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 14.0
		# Item slots (empty frames until the item system lands).
		for k in info["item_slots"]:
			draw_rect(Rect2(size.x - 22 - k * 16, 71, 12, 12), Color("8a5c21"), false, 1.5)
		if not str(info["next"]).is_empty():
			draw_string(font, Vector2(8, 95), info["next"], HORIZONTAL_ALIGNMENT_LEFT, size.x - 16, 11, Color("8fe0ff"))

	## WC3 hero button: portrait in a golden ring, level bottom-right, "+"
	## while skill points wait, F-key top-left, HP and mana bars below.
	func _draw_avatar(info: Dictionary) -> void:
		var font := get_theme_default_font()
		var dead: bool = info["dead"]
		var team: Color = info["color"]
		var side := size.x
		var c := Vector2(side / 2.0, side / 2.0)
		draw_rect(Rect2(Vector2.ZERO, Vector2(side, side)), Color(0.07, 0.05, 0.03, 0.9))
		draw_circle(c, side * 0.42, team.darkened(0.55) if not dead else Color(0.2, 0.2, 0.2))
		var gold := Color("ffcf5a") if not dead else Color(0.45, 0.45, 0.45)
		if info["selected"]:
			gold = gold.lightened(0.3)
		if _flash > 0.0:
			gold = gold.lerp(Color.WHITE, _flash)
		draw_arc(c, side * 0.42, 0, TAU, 40, gold, 3.0 + _flash * 2.0, true)
		draw_string(font, c + Vector2(-side / 2.0, 7), info["initials"], HORIZONTAL_ALIGNMENT_CENTER, side, 20,
			Color("f2dcae") if not dead else Color(0.6, 0.6, 0.6))
		# F-key top-left, level bottom-right.
		draw_rect(Rect2(1, 1, 20, 14), Color(0, 0, 0, 0.6))
		draw_string(font, Vector2(1, 12), "F%d" % (index + 1), HORIZONTAL_ALIGNMENT_CENTER, 20, 10, Color("e8a33a"))
		draw_circle(Vector2(side - 11, side - 11), 10.0, Color("2a1a08"))
		draw_arc(Vector2(side - 11, side - 11), 10.0, 0, TAU, 20, Color("e8a33a"), 1.5, true)
		draw_string(font, Vector2(side - 21, side - 6), str(info["level"]), HORIZONTAL_ALIGNMENT_CENTER, 20, 12, Color("ffd34a"))
		if info["points"] > 0 and not dead:
			var pulse := 0.6 + 0.4 * absf(sin(Time.get_ticks_msec() / 260.0))
			draw_rect(Rect2(side - 20, 1, 19, 16), Color(0.55, 0.38, 0.0, pulse))
			draw_string(font, Vector2(side - 20, 14), "+", HORIZONTAL_ALIGNMENT_CENTER, 19, 15, Color("ffe68a"))
		var y := side + 4
		if dead:
			var txt: String = "Revive" if info["revive_frac"] < 0.0 else "%d%%" % roundi(info["revive_frac"] * 100.0)
			if info["revive_frac"] >= 0.0:
				_bar(Rect2(2, y, side - 4, 6), info["revive_frac"], Color("e8a33a"))
			draw_string(font, Vector2(0, y + 18), txt, HORIZONTAL_ALIGNMENT_CENTER, side, 11, Color("e8473a"))
			return
		_bar(Rect2(2, y, side - 4, 6), info["hp_frac"], Color("4fd64a"))
		_bar(Rect2(2, y + 9, side - 4, 6), info["mana_frac"], Color("4a8cff"))

	func _bar(r: Rect2, frac: float, color: Color) -> void:
		draw_rect(r.grow(1.0), Color(0, 0, 0, 0.8))
		draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(frac, 0.0, 1.0), r.size.y)), color)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 6)


func _process(_delta: float) -> void:
	if world == null:
		return
	var n: int = world.heroes.heroes_of(local_player).size()
	while _cards.size() < n:
		var c := HeroCard.new()
		c.panel = self
		c.index = _cards.size()
		c.name = "Hero%d" % c.index
		add_child(c)
		_cards.append(c)
	for i in _cards.size():
		_cards[i].visible = i < n


## Draw data for card `i`, or {} if there is no such hero.
func card_info(i: int) -> Dictionary:
	var recs: Array = world.heroes.heroes_of(local_player)
	if i >= recs.size():
		return {}
	var r = recs[i]
	var ud: GameData.UnitDef = world.data.units[r.type_id]
	var info := {"name": ud.name, "initials": CommandCard._initials(ud.name), "level": r.level,
		"points": r.points, "dead": r.dead, "selected": selected.has(r.entity_id),
		"color": Color("d8402f") if local_player == 0 else Color("3f7fe8")}
	if r.dead:
		if r.altar_id >= 0:
			var total: int = world.heroes.revive_ticks(r)
			info["status"] = "Reviving  %ds" % ceili(float(r.revive_left) / World.TICK_RATE)
			info["revive_frac"] = 1.0 - float(r.revive_left) / maxi(total, 1)
		else:
			info["status"] = "Fallen"
			info["revive_frac"] = -1.0
			info["hint"] = "Click to revive: %s, %ds" % [CommandCard.cost_text(world.heroes.revive_cost(r)),
				roundi(float(world.heroes.revive_ticks(r)) / World.TICK_RATE)]
		return info
	var e: Entity = world.get_entity(r.entity_id)
	if e == null:
		return {}
	# Evolved heroes show their form's name (Winged Queen, Empress...).
	info["name"] = world.data.units[e.type_id].name
	var max_hp := world.max_hp(e)
	var max_mana := world.abilities.max_mana(e)
	info["hp_frac"] = float(e.hp) / maxi(max_hp, 1)
	info["hp_text"] = "%d / %d" % [e.hp, max_hp]
	info["mana_frac"] = float(world.abilities.mana(e)) / maxi(max_mana, 1)
	info["mana_text"] = "%d / %d" % [world.abilities.mana(e), max_mana]
	var next: int = world.heroes.xp_to_next(r)
	var prev: int = world.data.heroes[r.type_id].xp_for_level(r.level)
	info["xp_frac"] = 1.0 if next < 0 else float(r.xp - prev) / maxi(next - prev, 1)
	info["xp_text"] = "Max level" if next < 0 else "XP %d / %d" % [r.xp, next]
	info["item_slots"] = world.heroes.item_slots(r)
	info["next"] = ""
	for u: Dictionary in world.heroes.unlock_path(e):
		if not u["unlocked"]:
			info["next"] = "Next at %d: %s" % [u["level"], u["name"]]
			break
	var st = world.heroes.stats(e)
	info["attrs"] = [] if st.primary.is_empty() else [["STR", st.str_pts, st.primary == "str"],
		["AGI", st.agi_pts, st.primary == "agi"], ["INT", st.int_pts, st.primary == "int"]]
	return info


## Entity id of the player's n-th hero (F1 = 0) if alive, or -1.
func hero_id(n: int) -> int:
	var recs: Array = world.heroes.heroes_of(local_player)
	if n < recs.size() and not recs[n].dead:
		return recs[n].entity_id
	return -1


## Entity id of the player's first living hero (F1), or -1.
func first_hero_id() -> int:
	for r in world.heroes.heroes_of(local_player):
		if not r.dead:
			return r.entity_id
	return -1


## Celebrate a level-up or revive on the hero's card.
func flash_hero(entity_id: int) -> void:
	var recs: Array = world.heroes.heroes_of(local_player)
	for i in mini(recs.size(), _cards.size()):
		if recs[i].entity_id == entity_id:
			_cards[i].flash()


func _on_card_clicked(i: int, double: bool) -> void:
	var recs: Array = world.heroes.heroes_of(local_player)
	if i >= recs.size():
		return
	var r = recs[i]
	if r.dead:
		if r.altar_id < 0:
			revive_requested.emit(r.type_id)
	else:
		hero_selected.emit(r.entity_id, double)
