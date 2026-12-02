## State and undoable edits of tech_graph.gd (split out to keep files short).
## Chain: tech_graph_edits.gd <- tech_graph_view.gd <- tech_graph.gd; always
## instantiate tech_graph.gd.
extends VBoxContainer

signal status(text: String)
signal title_changed
signal open_record(data_type: String, id: String)

const ETheme = preload("res://editor/ui/editor_theme.gd")
const Icons = preload("res://editor/ui/icons.gd")
const W = preload("res://editor/ui/widgets.gd")
const Balance = preload("res://editor/core/balance.gd")
const JsonIO = preload("res://editor/core/json_io.gd")
const Paths = preload("res://editor/core/paths.gd")
## The game's tree layout (rows = mutation depth, columns by parents), so the
## editor and the in-game Evolution Tree arrange a faction the same way.
const EvolutionTree = preload("res://sim/evolution_tree.gd")

const COL_W := 300.0
const ROW_H := 150.0
const UNIT_COLOR := Color("#3b6ea8")
const MUT_COLOR := Color("#9c6d22")

var repo
var history
var faction := ""

var _graph: GraphEdit
var _faction_pick: OptionButton
var _layout: Dictionary = {}
var _rebuilding := false
var _built := false


## Rebuilds the graph; tech_graph_view.gd implements it.
func refresh() -> void:
	pass


# --- Edits (shared data history) ---

func _commit(label: String, changes: Dictionary) -> void:
	var before := {}
	for key: String in changes:
		var parts := key.split("/")
		before[key] = repo.get_data(parts[0], parts[1]).duplicate(true)
	var apply := func(records: Dictionary) -> void:
		for key: String in records:
			var parts := key.split("/")
			repo.set_record(parts[0], parts[1], records[key])
		refresh()
		title_changed.emit()
	apply.call(changes)
	history.push(label, apply.bind(before), apply.bind(changes))


func _set_field(mid: String, path: Array, value: Variant) -> void:
	if _rebuilding:
		return
	var m: Dictionary = repo.get_data("mutation", mid).duplicate(true)
	var parent: Dictionary = m
	for i in path.size() - 1:
		parent = parent.get_or_add(path[i], {})
	if parent.get(path[-1]) == value:
		return
	parent[path[-1]] = value
	var old: Dictionary = repo.get_data("mutation", mid).duplicate(true)
	var apply := func(d: Dictionary) -> void:
		repo.set_record("mutation", mid, d)
		title_changed.emit()
	# Spin boxes keep focus: update the record without rebuilding the graph.
	apply.call(m)
	history.push("%s: %s" % [mid, ".".join(PackedStringArray(path))], func() -> void:
		apply.call(old)
		refresh(), func() -> void:
		apply.call(m)
		refresh(), "graph/%s/%s" % [mid, path])
	status.emit("%s %s = %s" % [mid, ".".join(PackedStringArray(path)), value])


## Moves a mutation to another building, keeping both buildings' mutates
## lists in step (validate.py checks that they agree).
func _set_building(mid: String, bid: String) -> void:
	if _rebuilding:
		return
	var m: Dictionary = repo.get_data("mutation", mid).duplicate(true)
	var old_bid := str(m.get("building", ""))
	if old_bid == bid:
		return
	m["building"] = bid
	var changes := {"mutation/%s" % mid: m}
	if repo.has("building", old_bid):
		var ob: Dictionary = repo.get_data("building", old_bid).duplicate(true)
		ob["mutates"] = (ob.get("mutates", []) as Array).filter(func(x: Variant) -> bool: return x != mid)
		changes["building/%s" % old_bid] = ob
	var nb: Dictionary = repo.get_data("building", bid).duplicate(true)
	if not (nb.get("mutates", []) as Array).has(mid):
		nb["mutates"] = (nb.get("mutates", []) as Array) + [mid]
	changes["building/%s" % bid] = nb
	_commit("Move %s to %s" % [mid, bid], changes)
	status.emit("%s now happens in %s" % [mid, nb.get("name", bid)])


func _on_connect(from: StringName, _from_port: int, to: StringName, _to_port: int) -> void:
	var a := str(from)
	var b := str(to)
	if a.begins_with("u_") and b.begins_with("m_"):
		var mid := b.substr(2)
		var m: Dictionary = repo.get_data("mutation", mid).duplicate(true)
		m["from_unit"] = a.substr(2)
		_commit("Set %s source" % mid, {"mutation/%s" % mid: m})
	elif a.begins_with("m_") and b.begins_with("u_"):
		var mid := a.substr(2)
		var m: Dictionary = repo.get_data("mutation", mid).duplicate(true)
		m["to_unit"] = b.substr(2)
		_commit("Set %s result" % mid, {"mutation/%s" % mid: m})
	elif a.begins_with("u_") and b.begins_with("u_"):
		_new_mutation(a.substr(2), b.substr(2))
	else:
		status.emit("Connect units to mutations: unit → mutation → unit")


func _new_mutation(src: String, dst: String) -> void:
	if src == dst:
		status.emit("A unit cannot mutate into itself")
		return
	# Prefer a building that already hosts mutations for this faction.
	var bid := ""
	for b: String in repo.ids("building"):
		var bd: Dictionary = repo.get_data("building", b)
		if bd.get("faction") == faction and not (bd.get("mutates", []) as Array).is_empty():
			bid = b
			break
	if bid.is_empty():
		for b: String in repo.ids("building"):
			if repo.get_data("building", b).get("faction") == faction:
				bid = b
				break
	var mid: String = repo.unique_id("mut_%s_to_%s" % [src, dst.trim_prefix(faction.trim_suffix("s") + "_")])
	var m := {"id": mid, "from_unit": src, "building": bid, "to_unit": dst, "cost": {"food": 25, "minerals": 25}, "time": 15}
	var changes := {"mutation/%s" % mid: m}
	if not bid.is_empty():
		var bd: Dictionary = repo.get_data("building", bid).duplicate(true)
		bd["mutates"] = (bd.get("mutates", []) as Array) + [mid]
		changes["building/%s" % bid] = bd
	var spos := Vector2.ZERO
	var dpos := Vector2.ZERO
	for c in _graph.get_children():
		if c.name == "u_" + src:
			spos = c.position_offset
		elif c.name == "u_" + dst:
			dpos = c.position_offset
	_layout.get_or_add(faction, {})["m:" + mid] = [(spos.x + dpos.x) / 2.0, (spos.y + dpos.y) / 2.0 + 40.0]
	_commit("New mutation %s" % mid, changes)
	status.emit("Created %s in %s. Pick the building and cost on the new node." % [mid, bid])


func _on_disconnect(from: StringName, _fp: int, to: StringName, _tp: int) -> void:
	status.emit("A mutation always needs a source and a result: drag a new link onto the port to re-point it, or select the mutation and press Del")


func _on_delete_nodes(nodes: Array[StringName]) -> void:
	var changes := {}
	var n := 0
	for name: StringName in nodes:
		var s := str(name)
		if not s.begins_with("m_"):
			status.emit("Units are deleted in the Data editor; here you remove mutations")
			continue
		var mid := s.substr(2)
		changes["mutation/%s" % mid] = {}
		n += 1
		for bid: String in repo.ids("building"):
			var key := "building/%s" % bid
			var bd: Dictionary = changes.get(key, repo.get_data("building", bid)).duplicate(true)
			if (bd.get("mutates", []) as Array).has(mid):
				bd["mutates"] = (bd["mutates"] as Array).filter(func(x: Variant) -> bool: return x != mid)
				changes[key] = bd
	if n > 0:
		_commit("Delete %d mutation(s)" % n, changes)
		status.emit("Deleted %d mutation(s). Ctrl+Z restores them." % n)
