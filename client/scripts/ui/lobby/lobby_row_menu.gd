## The per-row "..." popup: every advanced setting of the slot in one view
## (no sub-menus): start location (also settable by clicking a number on the
## map), and for a Computer its difficulty and personality, for a player the
## name. Keeps the slot rows to the columns that matter most.
extends RefCounted

const LT = preload("res://scripts/ui/lobby/lobby_theme.gd")

const DIFFICULTIES := [["easy", "Easy"], ["medium", "Normal"], ["hard", "Hard"], ["brutal", "Brutal"]]
const PERSONALITIES := [["balanced", "Balanced"], ["rusher", "Rusher"], ["turtle", "Turtle"],
	["macro", "Macro"], ["harasser", "Harasser"]]


## Opens under `anchor`; `on_edit(line)` runs after each change.
static func open(anchor: Control, s: Dictionary, start_count: int, on_edit: Callable) -> PopupPanel:
	var pop := PopupPanel.new()
	pop.theme = LT.theme()
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 12)
	g.add_theme_constant_override("v_separation", 8)
	pop.add_child(g)
	g.add_child(LT.caps("Start location"))
	var start := OptionButton.new()
	start.add_item("Auto")
	for k in start_count:
		start.add_item(str(k + 1))
	start.select(int(s.get("start_location", -1)) + 1)
	start.item_selected.connect(func(k: int) -> void:
		s["start_location"] = k - 1
		on_edit.call("start " + ("auto" if k == 0 else str(k))))
	g.add_child(start)
	if s["kind"] == "bot":
		g.add_child(LT.caps("Difficulty"))
		var d := OptionButton.new()
		for e: Array in DIFFICULTIES:
			d.add_item(e[1])
		d.select(maxi(0, DIFFICULTIES.map(func(e: Array) -> String: return e[0]).find(str(s.get("difficulty", "medium")))))
		d.item_selected.connect(func(k: int) -> void:
			s["difficulty"] = DIFFICULTIES[k][0]
			on_edit.call("difficulty " + str(DIFFICULTIES[k][1])))
		g.add_child(d)
		g.add_child(LT.caps("Personality"))
		var p := OptionButton.new()
		for e: Array in PERSONALITIES:
			p.add_item(e[1])
		p.select(maxi(0, PERSONALITIES.map(func(e: Array) -> String: return e[0]).find(str(s.get("personality", "balanced")))))
		p.item_selected.connect(func(k: int) -> void:
			s["personality"] = PERSONALITIES[k][0]
			on_edit.call("personality " + str(PERSONALITIES[k][1])))
		g.add_child(p)
	else:
		g.add_child(LT.caps("Name"))
		var n := LineEdit.new()
		n.text = str(s.get("name", ""))
		n.max_length = 20
		n.custom_minimum_size.x = 180
		n.text_submitted.connect(func(t: String) -> void:
			s["name"] = t.strip_edges() if not t.strip_edges().is_empty() else s["name"]
			on_edit.call("renamed to " + str(s["name"]))
			pop.hide())
		g.add_child(n)
	anchor.add_child(pop)
	pop.popup_hide.connect(pop.queue_free)
	var at := anchor.get_screen_position() + Vector2(0, anchor.size.y + 4)
	pop.popup(Rect2i(Vector2i(at), Vector2i.ZERO))
	return pop
