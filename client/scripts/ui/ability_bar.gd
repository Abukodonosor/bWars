## WC3-style ability bar for the active subgroup's caster (hero or unit):
## one slot per ability with hotkey (Q W E R, T), cooldown sweep, mana cost,
## rank pips, autocast / toggle state; a learn row with "+" buttons and a
## skill-point badge for heroes. Reads the World, emits intents; game.gd turns
## them into Commands (the client never writes sim state).
##   left-click / hotkey      cast (unit/point abilities arm targeting)
##   right-click              toggle autocast (abilities that allow it)
##   Ctrl + hotkey / "+"      learn the next rank
extends PanelContainer

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const GameData = preload("res://sim/game_data.gd")
const AbilityOrders = preload("res://scripts/ability_orders.gd")
const IconLibrary = preload("res://scripts/ui/icon_library.gd")

signal cast_pressed(ability_id: String)
signal learn_pressed(ability_id: String)
signal autocast_pressed(ability_id: String)

const SLOT_SIZE := Vector2(60, 60)
const MAX_SLOTS := 12
const COLUMNS := 6
const AMBER := Color("e8a33a")
const INK := Color("f2dcae")
const MANA := Color("4a8cff")
const DIM := Color("5e5140")

var world: World
var local_player := 0
var active: Array[int] = []

var _title: Label
var _points: Label
var _grid: GridContainer
var _slots: Array[AbilitySlot] = []
var _learn: Array[Button] = []
## The unit the bar currently describes, and its ability ids in slot order.
var _unit: Entity
var _abilities: Array[String] = []
## Set by dock(): compact single-row layout inside the centre info panel.
var _docked := false


## One drawn ability button.
class AbilitySlot extends Button:
	var ability_id := ""
	var hotkey := ""
	var glyph := ""
	var color := Color.WHITE
	var rank := 0
	var max_rank := 1
	var mana_cost := 0
	var cooldown_frac := 0.0
	var cooldown_secs := 0.0
	var autocast_on := false
	var can_autocast := false
	var toggled_on := false
	var passive := false
	var low_mana := false
	## > 0: a hero unlock not owned yet (or a choice not taken); drawn greyed with its level.
	var locked_level := 0
	var _phase := 0.0

	func _ready() -> void:
		custom_minimum_size = SLOT_SIZE
		focus_mode = Control.FOCUS_NONE
		theme_type_variation = &"CommandButton"
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _process(delta: float) -> void:
		if autocast_on:
			_phase = fmod(_phase + delta * 1.5, 1.0)
			queue_redraw()

	func _draw() -> void:
		if ability_id.is_empty():
			return
		var font := get_theme_default_font()
		var learned := rank > 0
		var c := size / 2.0 + Vector2(0, -4)
		var ink := INK if learned else DIM
		# Icon: a faceted gem in the ability's colour with its initials.
		var gem := color if learned else color.darkened(0.7)
		var pts := PackedVector2Array()
		for i in 6:
			pts.append(c + Vector2.from_angle(TAU * i / 6.0 - PI / 2) * 19.0)
		draw_colored_polygon(pts, gem.darkened(0.35))
		var inner := PackedVector2Array()
		for p in pts:
			inner.append(c + (p - c) * 0.72)
		draw_colored_polygon(inner, gem)
		draw_polyline(pts + PackedVector2Array([pts[0]]), Color(0, 0, 0, 0.6), 1.5, true)
		draw_string(font, c + Vector2(-18, 6), glyph, HORIZONTAL_ALIGNMENT_CENTER, 36, 15,
			Color(0.08, 0.05, 0.02) if learned else DIM)
		# Generated icon art covers the gem when the set has this ability (icon_library.gd).
		if IconLibrary.has_icon(ability_id):
			var side := minf(size.x, size.y) - 4.0
			draw_texture_rect(IconLibrary.icon_sized(ability_id, "abilities", "normal" if learned else "disabled",
				int(side)), Rect2((size - Vector2(side, side)) / 2.0, Vector2(side, side)), false)
		if passive:
			draw_arc(c, 23.0, 0, TAU, 32, Color(INK, 0.35), 1.0, true)
		# Cooldown sweep: a dark wedge shrinking clockwise from 12 o'clock.
		if cooldown_frac > 0.0:
			var wedge := PackedVector2Array([size / 2.0])
			var steps := 32
			for i in steps + 1:
				var ang := -PI / 2 + TAU * (1.0 - cooldown_frac) + TAU * cooldown_frac * i / steps
				wedge.append(size / 2.0 + Vector2.from_angle(ang) * size.length())
			var clipped := Geometry2D.intersect_polygons(wedge,
				PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]))
			for poly in clipped:
				draw_colored_polygon(poly, Color(0, 0, 0, 0.62))
			var secs := "%d" % ceili(cooldown_secs) if cooldown_secs >= 1.0 else "%.1f" % cooldown_secs
			draw_string(font, Vector2(0, size.y / 2 + 7), secs, HORIZONTAL_ALIGNMENT_CENTER, size.x, 19, INK)
		elif low_mana and learned:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.1, 0.2, 0.6, 0.45))
		# Rank pips along the bottom.
		for i in max_rank:
			var x := size.x / 2 + (i - (max_rank - 1) / 2.0) * 8.0
			draw_rect(Rect2(x - 2.5, size.y - 7, 5, 4), AMBER if i < rank else Color(0, 0, 0, 0.6))
		# Mana cost, bottom right.
		if mana_cost > 0:
			draw_string(font, Vector2(0, size.y - 10), str(mana_cost), HORIZONTAL_ALIGNMENT_RIGHT, size.x - 4, 11,
				MANA.lightened(0.3) if not low_mana else Color("e8473a"))
		# Hotkey badge.
		if not hotkey.is_empty():
			draw_rect(Rect2(3, 3, 15, 15), Color(0, 0, 0, 0.6))
			draw_string(font, Vector2(3, 15), hotkey, HORIZONTAL_ALIGNMENT_CENTER, 15, 12, AMBER if learned else DIM)
		if locked_level > 0:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.55))
			draw_string(font, Vector2(0, size.y / 2 + 6), "Lv %d" % locked_level, HORIZONTAL_ALIGNMENT_CENTER,
				size.x, 15, Color("c8b080"))
		if toggled_on:
			draw_rect(Rect2(Vector2.ONE * 1.5, size - Vector2.ONE * 3), Color("4dff5e"), false, 3.0)
		if autocast_on:
			# Marching gold border, WC3's autocast swirl.
			var per := 2.0 * (size.x + size.y)
			for k in 8:
				var t := fmod((k / 8.0 + _phase), 1.0) * per
				draw_circle(_perimeter(t), 3.0, Color("ffd34a"))
		elif can_autocast and learned:
			draw_rect(Rect2(Vector2.ONE, size - Vector2.ONE * 2), Color(AMBER, 0.45), false, 1.0)

	## WC3-style tooltip (tooltip.gd), hotkey in gold; same text as before.
	func _make_custom_tooltip(for_text: String) -> Object:
		return preload("tooltip.gd").from_text(for_text, hotkey)

	func _perimeter(t: float) -> Vector2:
		var w := size.x - 4
		var h := size.y - 4
		if t < w:
			return Vector2(2 + t, 2)
		t -= w
		if t < h:
			return Vector2(2 + w, 2 + t)
		t -= h
		if t < w:
			return Vector2(2 + w - t, 2 + h)
		return Vector2(2, 2 + h - (t - w))


func _ready() -> void:
	theme_type_variation = &"InsetPanel"
	mouse_filter = Control.MOUSE_FILTER_STOP
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 3)
	add_child(col)
	var head := HBoxContainer.new()
	col.add_child(head)
	_title = Label.new()
	_title.theme_type_variation = &"MutedLabel"
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	_points = Label.new()
	_points.name = "Points"
	_points.add_theme_color_override("font_color", Color("ffd34a"))
	head.add_child(_points)
	# Each cell: its learn "+" over the slot; bottom-aligned so rows line up.
	_grid = GridContainer.new()
	_grid.columns = COLUMNS
	_grid.add_theme_constant_override("h_separation", 6)
	_grid.add_theme_constant_override("v_separation", 4)
	col.add_child(_grid)
	for i in MAX_SLOTS:
		var cell := VBoxContainer.new()
		cell.alignment = BoxContainer.ALIGNMENT_END
		cell.add_theme_constant_override("separation", 2)
		_grid.add_child(cell)
		var plus := Button.new()
		plus.name = "Learn%d" % i
		plus.text = "+"
		plus.focus_mode = Control.FOCUS_NONE
		plus.custom_minimum_size = Vector2(SLOT_SIZE.x, 18)
		plus.add_theme_font_size_override("font_size", 13)
		plus.pressed.connect(func() -> void: learn_pressed.emit(_abilities[i]))
		cell.add_child(plus)
		_learn.append(plus)
		var s := AbilitySlot.new()
		s.name = "Slot%d" % i
		s.gui_input.connect(_on_slot_input.bind(i))
		s.pressed.connect(func() -> void: _press(i))
		cell.add_child(s)
		_slots.append(s)
	visible = false


## Docked into the centre info panel beside the stats (WC3/SC2 style):
## a compact grid (`columns` wide), no own title (the panel shows name and
## level) and no frame; each "+" learn button becomes a badge on its slot's
## corner so learning costs no extra row. The skill-point line stays.
func dock(columns := 4, slot_size := Vector2(46, 46)) -> void:
	_docked = true
	theme_type_variation = &""
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_grid.columns = columns
	_title.visible = false
	_points.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_points.add_theme_font_size_override("font_size", 12)
	var plus_style := StyleBoxFlat.new()
	plus_style.bg_color = Color(0.55, 0.38, 0.0, 0.95)
	plus_style.set_corner_radius_all(9)
	plus_style.set_content_margin_all(0)
	for i in MAX_SLOTS:
		_slots[i].custom_minimum_size = slot_size
		var plus := _learn[i]
		plus.reparent(_slots[i], false)
		plus.custom_minimum_size = Vector2(18, 18)
		for st in ["normal", "hover", "pressed", "disabled"]:
			plus.add_theme_stylebox_override(st, plus_style)
		plus.add_theme_font_size_override("font_size", 13)
		# Size after the styles: the theme's padding would otherwise have
		# grown it already.
		plus.size = Vector2(18, 18)
		plus.position = Vector2(slot_size.x - 19, 1)


## True when the bar owns the Q W E R T keys (a caster is in the active subgroup).
func has_bindings() -> bool:
	return visible and _unit != null


func shown_unit() -> Entity:
	return _unit if visible else null


func set_active(ids: Array[int]) -> void:
	active = ids
	refresh()


## Hotkey routing from game.gd: plain key casts, Ctrl+key learns. Returns true
## when the key belongs to the bar (even if the slot is not usable now, so the
## key never falls through to a command card button).
func handle_hotkey(keycode: Key, ctrl: bool) -> bool:
	if not has_bindings():
		return false
	var key := OS.get_keycode_string(keycode)
	for i in _abilities.size():
		if _slots[i].hotkey != key:
			continue
		if ctrl:
			if _learn[i].visible and not _learn[i].disabled:
				learn_pressed.emit(_abilities[i])
		else:
			_press(i)
		return true
	return false


func _press(i: int) -> void:
	if i >= _abilities.size():
		return
	var s := _slots[i]
	if s.rank <= 0 or s.passive:
		return
	cast_pressed.emit(_abilities[i])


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
	var u := AbilityOrders.bar_unit(world, local_player, active)
	if u == null:
		visible = false
		_unit = null
		return
	_unit = u
	_abilities = AbilityOrders.bar_abilities(world, u)
	visible = true
	var rec = world.heroes.record_of(u)
	var ud: GameData.UnitDef = world.data.units[u.type_id]
	var title := ""
	if rec != null:
		title = "%s  ·  Level %d" % [ud.name, rec.level]
		_points.text = "+%d skill point%s" % [rec.points, "" if rec.points == 1 else "s"] if rec.points > 0 else ""
	else:
		title = "%s abilities" % ud.name
		_points.text = ""
		if ud.mana > 0:
			title += "  ·  %s %d/%d" % ["Energy" if ud.energy else "Mana", world.abilities.mana(u),
				world.abilities.max_mana(u)]
	# One assignment per frame: a text that flips mid-frame re-sorts the HUD.
	_title.text = title
	var any_learnable := false
	for i in MAX_SLOTS:
		var s := _slots[i]
		var plus := _learn[i]
		s.get_parent().visible = i < _abilities.size()
		if i >= _abilities.size():
			s.visible = false
			plus.visible = false
			continue
		s.visible = true
		var ab := _abilities[i]
		var a: GameData.AbilityDef = world.data.abilities[ab]
		var lvl := world.abilities.level_of(u, ab)
		s.ability_id = ab
		s.glyph = _initials(a.name)
		s.color = _color_for(a)
		s.hotkey = AbilityOrders.hotkey_for(world, u, ab)
		s.rank = lvl
		s.max_rank = a.max_level
		s.passive = a.is_aura() or a.is_passive()
		s.mana_cost = a.mana_at(maxi(lvl, 1))
		s.low_mana = world.abilities.mana(u) < s.mana_cost
		var left := world.abilities.cooldown_left(u, ab)
		var total := maxi(1, world.abilities.cooldown_total(u, ab))
		s.cooldown_frac = clampf(float(left) / total, 0.0, 1.0) if left > 0 else 0.0
		s.cooldown_secs = float(left) / World.TICK_RATE
		s.can_autocast = a.autocast
		s.autocast_on = world.abilities.autocast_on(u, ab)
		s.toggled_on = world.abilities.toggled_on(u, ab)
		s.tooltip_text = _tooltip(u, a, lvl, rec)
		# Hero unlocks not owned yet: greyed with the level that brings them.
		var unlock_at: int = world.heroes.unlock_level(u, ab) if rec != null else 0
		s.locked_level = unlock_at if lvl <= 0 and unlock_at > 0 else 0
		if s.locked_level > 0:
			var why: String = world.heroes.learn_error(u, ab)
			var head := "Unlocks at level %d" % unlock_at
			if rec.level >= unlock_at:
				head = "Choice: pick with + (free, final)" if why.is_empty() else "Not chosen"
			s.tooltip_text = head + "\n" + s.tooltip_text
		s.queue_redraw()
		# Choice options: free "+" while the pick is open.
		var is_choice: bool = s.locked_level > 0 and rec.level >= unlock_at
		if is_choice:
			plus.visible = world.heroes.learn_error(u, ab).is_empty()
			plus.disabled = false
			plus.tooltip_text = "Choose %s (free; the other option is lost)" % a.name
			any_learnable = any_learnable or plus.visible
			continue
		# Learn buttons: heroes only, for its own 4 abilities (the aura ranks itself).
		var learnable: bool = rec != null and world.heroes.def_of(rec).abilities.has(ab)
		plus.visible = learnable and rec.points > 0
		if plus.visible:
			var reason: String = world.heroes.learn_error(u, ab)
			plus.disabled = not reason.is_empty()
			plus.tooltip_text = "Learn %s rank %d%s" % [a.name, lvl + 1,
				"" if reason.is_empty() else "\n" + reason.capitalize()]
			any_learnable = any_learnable or reason.is_empty()
	_points.modulate.a = 0.6 + 0.4 * absf(sin(Time.get_ticks_msec() / 300.0)) if any_learnable else 1.0
	if _docked:
		# Docked, the header only carries the skill-point badge.
		_points.get_parent().visible = not _points.text.is_empty()


func _tooltip(u: Entity, a: GameData.AbilityDef, lvl: int, rec) -> String:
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


static func _initials(name: String) -> String:
	var out := ""
	for w in name.split(" ", false):
		out += w[0]
	return out.substr(0, 2).to_upper()


## Colour by what the ability does, so the bar reads at a glance.
static func _color_for(a: GameData.AbilityDef) -> Color:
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
