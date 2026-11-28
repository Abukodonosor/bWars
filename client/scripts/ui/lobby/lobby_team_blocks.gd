## The slot area: rows grouped into framed team blocks in a two-column grid.
## Teams 1-4 each get a block with a coloured label (TEAM 1 · RED); in a
## free-for-all every player gets a block of one; players without a team
## (in a team game) and Open / Closed slots collect in the last blocks.
## 8 players in four teams show as 4 blocks of 2; 2v2 as 2 blocks of 2.
extends GridContainer

const MatchSlots = preload("res://sim/match_slots.gd")
const Palette = preload("res://scripts/ui/lobby/lobby_palette.gd")
const LT = preload("res://scripts/ui/lobby/lobby_theme.gd")
const SlotRow = preload("res://scripts/ui/lobby/lobby_slot_row.gd")

signal edited(log_line: String)
signal picked(index: int)


func _init() -> void:
	columns = 2
	add_theme_constant_override("h_separation", 14)
	add_theme_constant_override("v_separation", 10)


## Block groups: [{label, color, rows: [slot index]}], a pure function of
## the slots (also used by the headless test).
static func groups(slots: Array) -> Array:
	var out: Array = []
	var teamed := MatchSlots.active(slots).any(func(s: Dictionary) -> bool: return int(s.get("team", 0)) > 0)
	if teamed:
		for t in range(1, MatchSlots.MAX_TEAMS + 1):
			var rows := _indices(slots, func(s: Dictionary) -> bool: return MatchSlots.is_active(s) and int(s["team"]) == t)
			if not rows.is_empty():
				out.append({"label": "Team %d · %s" % [t, LT.TEAM_NAMES[t - 1]], "color": LT.TEAM_COLORS[t - 1], "rows": rows})
		var loose := _indices(slots, func(s: Dictionary) -> bool: return MatchSlots.is_active(s) and int(s["team"]) <= 0)
		if not loose.is_empty():
			out.append({"label": "No team", "color": Color("c9b48a"), "rows": loose})
	else:
		for i in slots.size():
			if MatchSlots.is_active(slots[i]):
				var c := int(slots[i].get("colour", 0))
				out.append({"label": Palette.name_of(c), "color": Palette.color(c), "rows": [i]})
	var empty := _indices(slots, func(s: Dictionary) -> bool: return not MatchSlots.is_active(s))
	if not empty.is_empty():
		out.append({"label": "Open slots", "color": Color("8a7a5a"), "rows": empty})
	return out


static func _indices(slots: Array, keep: Callable) -> Array:
	var out: Array = []
	for i in slots.size():
		if keep.call(slots[i]):
			out.append(i)
	return out


func show_slots(slots: Array, factions: Array, species: Dictionary, starts: int, selected: int) -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	for g: Dictionary in groups(slots):
		var b := LT.block(self, 660.0)
		(b.get_parent() as Control).size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		b.add_child(LT.caps(str(g["label"]), g["color"]))
		for i: int in g["rows"]:
			var r := SlotRow.new()
			r.setup(slots, i, factions, species, starts, i == selected)
			r.edited.connect(func(line: String) -> void: edited.emit(line))
			r.picked.connect(func(k: int) -> void: picked.emit(k))
			b.add_child(r)
