## Controls, state and the spawn list for sandbox_panel.gd.
extends PanelContainer

const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")
const Fixed = preload("res://sim/fixed.gd")
const GameData = preload("res://sim/game_data.gd")

const SandboxTools = preload("res://scripts/ui/sandbox_tools.gd")
const SNAPSHOT_PATH := "user://sandbox_snapshot.json"
const OWNERS: Array = [["You", 0], ["Enemy", 1], ["Neutral", -1]]
const SPEEDS: Array[int] = [1, 2, 4]

## The match controller (scripts/game.gd).
var game: Node
## Spawn list rows: {"id", "label", "faction", "kind"}; filtered into `list`.
var entries: Array[Dictionary] = []
## True after "Place": the next left click in the world spawns there.
var armed := false

var search: LineEdit
var list: ItemList
var filter_pick: OptionButton
var owner_pick: OptionButton
var count_spin: SpinBox
var level_spin: SpinBox
var status: Label
var unlimited_check: CheckBox
var build_check: CheckBox
var mutation_check: CheckBox
var pause_check: CheckBox
var ai_check: CheckBox
var passive_check: CheckBox
var fog_button: Button
var speed_buttons: Array[Button] = []
## Zones, carry and combo presets (sandbox_tools.gd); game.gd steps its runner.
var tools: Node
## Filter options: [label, kind ("all" | "faction" | "species"), id].
var _filters: Array = []
var _shown: Array[Dictionary] = []


# --- Spawn list ---

func load_entries(data: GameData) -> void:
	entries.clear()
	for id: String in data.units:
		var u: GameData.UnitDef = data.units[id]
		entries.append({"id": id, "label": "%s%s" % [u.name, " (hero)" if data.heroes.has(id) else ""],
			"faction": u.faction, "kind": "hero" if data.heroes.has(id) else "unit"})
	for id: String in data.buildings:
		var b: GameData.BuildingDef = data.buildings[id]
		entries.append({"id": id, "label": "%s (building)" % b.name, "faction": b.faction, "kind": "building"})
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["faction"] + a["label"] < b["faction"] + b["label"])
	_filters = [["All", "all", ""]]
	var fids := data.factions.keys()
	fids.sort()
	for f: String in fids:
		_filters.append([(data.factions[f] as GameData.FactionDef).name, "faction", f])
	var sids := data.species.keys()
	sids.sort()
	for s: String in sids:
		_filters.append(["  %s" % s.capitalize(), "species", s])
	filter_pick.clear()
	for f: Array in _filters:
		filter_pick.add_item(f[0])
	refresh_list()


## Entries passing the search text and the faction / species filter.
func filtered(text: String, filter_index: int) -> Array[Dictionary]:
	var data: GameData = game.world.data
	var f: Array = _filters[clampi(filter_index, 0, _filters.size() - 1)] if not _filters.is_empty() else ["All", "all", ""]
	var out: Array[Dictionary] = []
	var q := text.strip_edges().to_lower()
	for e: Dictionary in entries:
		if not q.is_empty() and not (e["label"].to_lower().contains(q) or e["id"].contains(q)):
			continue
		var only: Array = data.species_only.get(e["id"], [])
		match f[1]:
			"faction":
				if e["faction"] != f[2] or not only.is_empty():
					continue
			"species":
				if e["faction"] != data.species[f[2]] or (not only.is_empty() and not only.has(f[2])):
					continue
		out.append(e)
	return out


func refresh_list() -> void:
	_shown = filtered(search.text, filter_pick.selected)
	list.clear()
	for e in _shown:
		list.add_item("%s   [%s]" % [e["label"], e["id"]])
	if not _shown.is_empty():
		list.select(0)
