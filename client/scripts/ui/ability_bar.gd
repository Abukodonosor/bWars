## The spell strip of the centre panel: the active subgroup's abilities
## (ability_group.gd: a hero's own bar, or the union over every unit of the
## subgroup), one row of up to 8 large buttons with hotkeys, cooldown sweeps,
## mana costs, rank pips, ready-caster badges and autocast state; faint
## placeholders keep the grid tidy, a page arrow appears past 8. Hero spells
## first with "+" learn badges; a group's passives and auras are small icons
## in the header. Reads the World, emits intents (the client never writes
## sim state). Left-click / hotkey: cast (the ready caster closest to the
## target); right-click: toggle autocast; Ctrl + hotkey / "+": learn (heroes).
extends PanelContainer

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const GameData = preload("res://sim/game_data.gd")
const AbilityGroup = preload("ability_group.gd")
const AbilityText = preload("ability_text.gd")
const AbilitySlot = preload("ability_slot.gd")
const IconLibrary = preload("res://scripts/ui/icon_library.gd")

signal cast_pressed(ability_id: String)
signal learn_pressed(ability_id: String)
signal autocast_pressed(ability_id: String)

const PER_ROW := 8
const ROWS := 1
const MAX_SLOTS := PER_ROW * ROWS
const PASSIVE_ICON := 22

var world: World
var local_player := 0
var active: Array[int] = []

var _title: Label
var _passives: HBoxContainer
var _points: Label
var _page_button: Button
var _grid: GridContainer
var _slots: Array[AbilitySlot] = []
var _learn: Array[Button] = []
## The hero (or best caster) the strip describes, and the shown page's ability ids in slot order.
var _unit: Entity
var _abilities: Array[String] = []
var _model := {}
var _page := 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 3)
	add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	col.add_child(head)
	_title = Label.new()
	_title.theme_type_variation = &"MutedLabel"
	_title.add_theme_font_size_override("font_size", 12)
	head.add_child(_title)
	_passives = HBoxContainer.new()
	_passives.name = "Passives"
	_passives.add_theme_constant_override("separation", 3)
	_passives.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_passives)
	_points = Label.new()
	_points.name = "Points"
	_points.add_theme_color_override("font_color", Color("ffd34a"))
	_points.add_theme_font_size_override("font_size", 12)
	head.add_child(_points)
	_page_button = Button.new()
	_page_button.name = "PageButton"
	_page_button.text = "▶"
	_page_button.focus_mode = Control.FOCUS_NONE
	_page_button.tooltip_text = "More abilities"
	_page_button.pressed.connect(func() -> void: _page += 1)
	_page_button.custom_minimum_size = Vector2(22, 18)   # small: the header stays icon-high
	_page_button.add_theme_font_size_override("font_size", 11)
	head.add_child(_page_button)
	_grid = GridContainer.new()
	_grid.columns = PER_ROW
	_grid.add_theme_constant_override("h_separation", 6)
	_grid.add_theme_constant_override("v_separation", 4)
	col.add_child(_grid)
	for i in MAX_SLOTS:
		var s := AbilitySlot.new()
		s.name = "Slot%d" % i
		s.gui_input.connect(_on_slot_input.bind(i))
		s.pressed.connect(func() -> void: _press(i))
		_grid.add_child(s)
		_slots.append(s)
		_learn.append(_make_plus(s, i))
	dock()


## Slot size and columns (hud_layout.gd sizes the strip from the screen).
func dock(columns := PER_ROW, slot_size := Vector2(48, 48)) -> void:
	_grid.columns = columns
	for i in _slots.size():
		_slots[i].custom_minimum_size = slot_size
		_learn[i].position = Vector2(slot_size.x - 19, 1)


func _make_plus(s: AbilitySlot, i: int) -> Button:
	var plus := Button.new()
	plus.name = "Learn%d" % i
	plus.text = "+"
	plus.focus_mode = Control.FOCUS_NONE
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.55, 0.38, 0.0, 0.95)
	st.set_corner_radius_all(9)
	st.set_content_margin_all(0)
	for k in ["normal", "hover", "pressed", "disabled"]:
		plus.add_theme_stylebox_override(k, st)
	plus.add_theme_font_size_override("font_size", 13)
	plus.pressed.connect(func() -> void: learn_pressed.emit(_abilities[i]))
	s.add_child(plus)
	plus.size = Vector2(18, 18)
	plus.visible = false
	return plus


## True when the strip owns its hotkeys (a caster is in the active subgroup).
func has_bindings() -> bool:
	return visible and _unit != null


func shown_unit() -> Entity:
	return _unit if visible else null


func set_active(ids: Array[int]) -> void:
	if ids != active:
		_page = 0
	active = ids
	refresh()


## Plain key casts, Ctrl+key learns; every ability of the subgroup answers
## its key, on any page. True when the key belongs to the strip.
func handle_hotkey(keycode: Key, ctrl: bool) -> bool:
	if not has_bindings():
		return false
	var key := OS.get_keycode_string(keycode)
	for ab: String in _model.get("abilities", []):
		if _model["hotkeys"].get(ab, "") != key:
			continue
		var i := _abilities.find(ab)
		if ctrl:
			if i >= 0 and _learn[i].visible and not _learn[i].disabled:
				learn_pressed.emit(ab)
		elif i >= 0:
			_press(i)
		elif _usable(ab):
			cast_pressed.emit(ab)
		return true
	return false


func _press(i: int) -> void:
	if i < _abilities.size() and _slots[i].rank > 0 and not _slots[i].passive:
		cast_pressed.emit(_abilities[i])


func _usable(ab: String) -> bool:
	var a: GameData.AbilityDef = world.data.abilities[ab]
	var rep: Entity = _model["rep"].get(ab)
	return rep != null and world.abilities.level_of(rep, ab) > 0 and not a.is_aura() and not a.is_passive()


func _on_slot_input(event: InputEvent, i: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		if i < _abilities.size() and _slots[i].can_autocast and _slots[i].rank > 0:
			autocast_pressed.emit(_abilities[i])
		accept_event()


func _process(_delta: float) -> void:
	refresh()


func refresh() -> void:
	if world == null:
		return
	_model = AbilityGroup.collect(world, local_player, active)
	var all: Array[String] = _model["abilities"]
	var hero: Entity = _model["hero"]
	_unit = hero if hero != null else (_model["rep"].get(all[0]) if not all.is_empty() else null)
	visible = true
	var pages := maxi(1, ceili(all.size() / float(MAX_SLOTS)))
	_page = posmod(_page, pages)
	_page_button.visible = pages > 1
	_abilities = all.slice(_page * MAX_SLOTS, (_page + 1) * MAX_SLOTS)
	var rec = world.heroes.record_of(hero) if hero != null else null
	var title := "Abilities" if not all.is_empty() or not _model["passives"].is_empty() else ""
	if rec != null:
		title = "%s  ·  Level %d" % [world.data.units[hero.type_id].name, rec.level]
	if pages > 1:
		title += "  (%d/%d)" % [_page + 1, pages]
	# One assignment per frame: a text that flips mid-frame re-sorts the HUD.
	_title.text = title
	_points.text = ("+%d skill point%s" % [rec.points, "" if rec.points == 1 else "s"]) if rec != null and rec.points > 0 else ""
	var learnable := false
	for i in MAX_SLOTS:
		learnable = _fill(i, rec) or learnable
	_points.modulate.a = 0.6 + 0.4 * absf(sin(Time.get_ticks_msec() / 300.0)) if learnable else 1.0
	_fill_passives()


## One slot; true when its "+" can be pressed now.
func _fill(i: int, rec) -> bool:
	var s := _slots[i]
	var plus := _learn[i]
	if i >= _abilities.size():
		if not s.ability_id.is_empty():
			s.ability_id = ""
			s.tooltip_text = ""
			s.queue_redraw()
		plus.visible = false
		return false
	var ab := _abilities[i]
	var a: GameData.AbilityDef = world.data.abilities[ab]
	var u: Entity = _model["rep"].get(ab)
	var lvl := world.abilities.level_of(u, ab) if u != null else 0
	s.ability_id = ab
	s.glyph = AbilityText.initials(a.name)
	s.color = AbilityText.color_for(a)
	s.tag = preload("card_tags.gd").ability(a)   # ATK / DEF / HEAL / BUFF / ABIL pill
	s.hotkey = _model["hotkeys"].get(ab, "")
	s.rank = lvl
	s.max_rank = a.max_level
	s.passive = a.is_aura() or a.is_passive()
	s.mana_cost = a.mana_at(maxi(lvl, 1))
	s.low_mana = u != null and world.abilities.mana(u) < s.mana_cost
	var left := world.abilities.cooldown_left(u, ab) if u != null else 0
	var total := maxi(1, world.abilities.cooldown_total(u, ab)) if u != null else 1
	s.cooldown_frac = clampf(float(left) / total, 0.0, 1.0) if left > 0 else 0.0
	s.cooldown_secs = float(left) / World.TICK_RATE
	s.can_autocast = a.autocast
	s.autocast_on = u != null and world.abilities.autocast_on(u, ab)
	s.toggled_on = u != null and world.abilities.toggled_on(u, ab)
	s.caster_count = int(_model["total"].get(ab, 1)) if rec == null else 1
	s.ready_count = int(_model["ready"].get(ab, 0))
	s.tooltip_text = (AbilityText.tooltip(world, u, a, lvl, rec) if u != null else a.name) \
		+ AbilityText.group_line(s.ready_count, s.caster_count)
	s.locked_level = 0
	plus.visible = false
	s.queue_redraw()
	if rec == null:
		return false
	return _fill_hero_learn(s, plus, u, a, lvl, rec)


## Hero unlocks greyed with their level, choices and the "+" learn badges.
func _fill_hero_learn(s: AbilitySlot, plus: Button, u: Entity, a: GameData.AbilityDef, lvl: int, rec) -> bool:
	var ab := a.id
	var unlock_at: int = world.heroes.unlock_level(u, ab)
	s.locked_level = unlock_at if lvl <= 0 and unlock_at > 0 else 0
	if s.locked_level > 0:
		var why: String = world.heroes.learn_error(u, ab)
		var head := "Unlocks at level %d" % unlock_at
		if rec.level >= unlock_at:
			head = "Choice: pick with + (free, final)" if why.is_empty() else "Not chosen"
		s.tooltip_text = head + "\n" + s.tooltip_text
		if rec.level >= unlock_at:
			plus.visible = why.is_empty()
			plus.disabled = false
			plus.tooltip_text = "Choose %s (free; the other option is lost)" % a.name
			return plus.visible
	# Learn buttons: for the hero's own 4 abilities (the aura ranks itself).
	plus.visible = world.heroes.def_of(rec).abilities.has(ab) and rec.points > 0
	if not plus.visible:
		return false
	var reason: String = world.heroes.learn_error(u, ab)
	plus.disabled = not reason.is_empty()
	plus.tooltip_text = "Learn %s rank %d%s" % [a.name, lvl + 1, "" if reason.is_empty() else "\n" + reason.capitalize()]
	return reason.is_empty()


## Group passives and auras: small icons with their tooltip.
func _fill_passives() -> void:
	var list: Array[String] = _model.get("passives", [])
	while _passives.get_child_count() < list.size():
		var t := TextureRect.new()
		t.custom_minimum_size = Vector2(PASSIVE_ICON, PASSIVE_ICON)
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.mouse_filter = Control.MOUSE_FILTER_PASS
		_passives.add_child(t)
	for i in _passives.get_child_count():
		var t: TextureRect = _passives.get_child(i)
		t.visible = i < list.size()
		if not t.visible:
			continue
		var a: GameData.AbilityDef = world.data.abilities[list[i]]
		t.texture = IconLibrary.icon_sized(a.id, "abilities", "normal", PASSIVE_ICON)
		t.tooltip_text = "%s (%s)\n%s" % [a.name, "aura" if a.is_aura() else "passive", a.description]


## Colour by what the ability does (game_orders.gd tints the cast ring with it).
static func _color_for(a: GameData.AbilityDef) -> Color:
	return AbilityText.color_for(a)
