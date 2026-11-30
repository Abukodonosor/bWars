## State and table/form refresh of data_editor.gd (split out to keep files
## short). data_editor.gd extends this and builds the UI and the edits.
extends VBoxContainer

signal status(text: String)
signal title_changed

const ETheme = preload("res://editor/ui/editor_theme.gd")
const Icons = preload("res://editor/ui/icons.gd")
const W = preload("res://editor/ui/widgets.gd")
const Paths = preload("res://editor/core/paths.gd")
const Balance = preload("res://editor/core/balance.gd")
const SchemaForm = preload("schema_form.gd")
const BalancePanel = preload("balance_panel.gd")

const TYPES := [["unit", "Units", "unit"], ["building", "Buildings", "building"], ["mutation", "Mutations", "graph"],
	["hero", "Heroes", "start"], ["ability", "Abilities", "noise"]]
const ID_RE := "^[a-z][a-z0-9_]*$"

var repo
var history
var current_type := "unit"
var current_id := ""

var _tabs: TabBar
var _tree: Tree
var _search: LineEdit
var _faction: OptionButton
var _form: SchemaForm
var _form_scroll: ScrollContainer
var _title: Label
var _subtitle: Label
var _banner: PanelContainer
var _banner_label: Label
var _balance: BalancePanel
var _sort_col := 0
var _sort_desc := false
var _selected_by_type := {}
var _built := false

# --- Refresh ---

func refresh() -> void:
	if not _built:
		return
	_refresh_table()
	_show_current()
	_update_tab_titles()


func _refresh_factions() -> void:
	_faction.clear()
	_faction.add_item("All factions")
	for f: String in repo.factions():
		_faction.add_item(f.capitalize())
		_faction.set_item_metadata(_faction.item_count - 1, f)


func _update_tab_titles() -> void:
	for i in TYPES.size():
		var t: String = TYPES[i][0]
		var bad: int = repo.invalid_ids(t).size()
		_tabs.set_tab_title(i, "%s  %d%s" % [TYPES[i][1], repo.ids(t).size(), "  ⚠" if bad > 0 else ""])
		_tabs.set_tab_icon(i, Icons.get_icon(TYPES[i][2], 16, ETheme.WARN if bad > 0 else ETheme.TEXT))


func _columns() -> Array:
	match current_type:
		"unit":
			return [["Name", 130], ["Faction", 62], ["T", 30], ["HP", 50], ["DPS", 46], ["Cost", 50]]
		"building":
			return [["Name", 150], ["Faction", 62], ["T", 30], ["HP", 54], ["Cost", 54]]
		"mutation":
			return [["Mutation", 160], ["Building", 104], ["Cost", 48], ["Time", 44]]
		"hero":
			return [["Name", 150], ["Faction", 62], ["HP", 54], ["Mana", 54]]
		_:
			return [["Name", 150], ["Kind", 66], ["CD", 44], ["Mana", 48]]


func _row_values(id: String) -> Array:
	var d: Dictionary = repo.get_data(current_type, id)
	var cost := func(c: Dictionary) -> int:
		var s := 0
		for k: String in c:
			s += int(c[k])
		return s
	match current_type:
		"unit":
			var m := Balance.unit_metrics(repo, id)
			return [str(d.get("name", id)), str(d.get("faction", "")), int(d.get("tier", 1)), int(d.get("hp", 0)),
				snappedf(m["dps"], 0.1), int(m["total_cost"])]
		"building":
			return [str(d.get("name", id)), str(d.get("faction", "")), int(d.get("tier", 1)), int(d.get("hp", 0)), cost.call(d.get("cost", {}))]
		"mutation":
			var a := str(repo.get_data("unit", str(d.get("from_unit", ""))).get("name", d.get("from_unit", "?")))
			var b := str(repo.get_data("unit", str(d.get("to_unit", ""))).get("name", d.get("to_unit", "?")))
			return ["%s → %s" % [a, b], str(repo.get_data("building", str(d.get("building", ""))).get("name", d.get("building", "?"))),
				cost.call(d.get("cost", {})), float(d.get("time", 0))]
		"hero":
			var bs: Dictionary = d.get("base_stats", {})
			return [str(d.get("name", id)), str(d.get("faction", "")), int(bs.get("hp", 0)), int(bs.get("mana", 0))]
		_:
			return [str(d.get("name", id)), str(d.get("kind", "")), float(d.get("cooldown", 0)), int(d.get("mana", 0))]


func _refresh_table() -> void:
	var cols := _columns()
	_tree.clear()
	_tree.columns = cols.size()
	for i in cols.size():
		var title: String = cols[i][0]
		if i == _sort_col:
			title += "  ▾" if _sort_desc else "  ▴"
		_tree.set_column_title(i, title)
		_tree.set_column_title_alignment(i, HORIZONTAL_ALIGNMENT_LEFT if i < 2 else HORIZONTAL_ALIGNMENT_RIGHT)
		_tree.set_column_expand(i, i == 0)
		_tree.set_column_custom_minimum_width(i, cols[i][1])
		_tree.set_column_clip_content(i, true)
	_sort_col = mini(_sort_col, cols.size() - 1)
	var root := _tree.create_item()
	var q := _search.text.strip_edges().to_lower()
	var fac: Variant = _faction.get_item_metadata(_faction.selected) if _faction.selected > 0 else null
	var invalid: Dictionary = repo.invalid_ids(current_type)
	var rows: Array = []
	for id: String in repo.ids(current_type):
		var d: Dictionary = repo.get_data(current_type, id)
		if fac != null and repo.faction_of(current_type, id) != fac:
			continue
		if not q.is_empty():
			var hay := "%s %s %s" % [id, d.get("name", ""), " ".join(PackedStringArray(d.get("tags", [])))]
			if not hay.to_lower().contains(q):
				continue
		rows.append([id, _row_values(id)])
	rows.sort_custom(func(a: Array, b: Array) -> bool:
		var va: Variant = a[1][_sort_col]
		var vb: Variant = b[1][_sort_col]
		if va == vb:
			return a[0] < b[0]
		return (va > vb) if _sort_desc else (va < vb))
	var to_select: TreeItem = null
	for r: Array in rows:
		var it := _tree.create_item(root)
		var id: String = r[0]
		it.set_metadata(0, id)
		var vals: Array = r[1]
		for i in vals.size():
			var v: Variant = vals[i]
			it.set_text(i, str(v) if not v is float else Balance.fmt(v))
			if i >= 2:
				it.set_text_alignment(i, HORIZONTAL_ALIGNMENT_RIGHT)
			if i == 1 and current_type in ["unit", "building", "hero"]:
				it.set_custom_color(i, ETheme.TEXT_DIM)
		it.set_tooltip_text(0, id)
		if invalid.has(id):
			it.set_icon(0, Icons.get_icon("warning", 14, ETheme.WARN))
			it.set_tooltip_text(0, "%s\n%s" % [id, invalid[id][0]["message"]])
		else:
			it.set_icon(0, Icons.get_icon("dot", 8, _faction_color(repo.faction_of(current_type, id))))
		if id == current_id:
			to_select = it
	if to_select != null:
		to_select.select(0)
		_tree.scroll_to_item(to_select)


func _faction_color(f: String) -> Color:
	var colors := {"ants": Color("#d9643b"), "spiders": Color("#9b6bd9"), "bees": Color("#e3c23b"), "leeches": Color("#3bb38a")}
	return colors.get(f, ETheme.NEUTRAL_COLOR)


func _show_current() -> void:
	if current_id.is_empty() or not repo.has(current_type, current_id):
		var ids: Array[String] = repo.ids(current_type)
		current_id = ids[0] if not ids.is_empty() else ""
	if current_id.is_empty():
		_title.text = "No records"
		_subtitle.text = ""
		_banner.visible = false
		_form.show_record(current_type, {}, [])
		_balance.show_record(current_type, "", {})
		return
	var d: Dictionary = repo.get_data(current_type, current_id)
	var errs: Array[Dictionary] = repo.validate_record(current_type, d)
	var focus: String = _form.focused_path()
	var scroll := _form_scroll.scroll_vertical
	_title.text = str(d.get("name", current_id))
	if current_type == "mutation" and not d.has("name"):
		_title.text = "%s  →  %s" % [repo.get_data("unit", str(d.get("from_unit", ""))).get("name", d.get("from_unit", "?")),
			repo.get_data("unit", str(d.get("to_unit", ""))).get("name", d.get("to_unit", "?"))]
	_subtitle.text = "%s  ·  %s  ·  data/%s" % [current_type, current_id, Paths.relative(repo.file_of(current_type, current_id)).trim_prefix("data/")]
	_banner.visible = true
	if errs.is_empty():
		_banner.add_theme_stylebox_override("panel", ETheme.box(Color("#1d2a1f"), 4, Color("#2f4a33"), 1, 10, 5))
		_banner_label.text = "Valid: passes schema/ and cross-reference checks (same rules as tools/validate.py)."
		_banner_label.add_theme_color_override("font_color", ETheme.OK)
	else:
		_banner.add_theme_stylebox_override("panel", ETheme.box(Color("#2e1d1d"), 4, Color("#5a2c2c"), 1, 10, 5))
		_banner_label.text = "%d problem%s. Fix the fields marked in red; the game and CI reject this record." % [errs.size(), "" if errs.size() == 1 else "s"]
		_banner_label.add_theme_color_override("font_color", ETheme.ERROR)
	_form.show_record(current_type, d, errs)
	_balance.show_record(current_type, current_id, d)
	# Rebuilding the form must not cost the user their place.
	_form.focus_path.call_deferred(focus)
	_restore_scroll.call_deferred(scroll)


func _restore_scroll(v: int) -> void:
	_form_scroll.scroll_vertical = v


func _set_type(t: String) -> void:
	if t == current_type:
		return
	_selected_by_type[current_type] = current_id
	current_type = t
	current_id = _selected_by_type.get(t, "")
	_sort_col = 0
	_sort_desc = false
	_tabs.current_tab = TYPES.map(func(x: Array) -> String: return x[0]).find(t)
	refresh()


func _select(id: String) -> void:
	if id == current_id:
		return
	current_id = id
	_show_current()


## Used by the screenshot tour and the tech graph's "open in data editor".
func select_record(t: String, id: String) -> void:
	_set_type(t)
	current_id = id
	refresh()


func show_first_invalid() -> void:
	for t: Array in TYPES:
		var bad: Dictionary = repo.invalid_ids(t[0])
		if not bad.is_empty():
			select_record(t[0], bad.keys()[0])
			return
