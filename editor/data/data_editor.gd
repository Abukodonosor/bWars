## Data editor module: a tab per data type, a sortable table of records, a
## form generated from schema/ with inline errors, and a live balance preview.
## Edits go to the shared DataRepo and the data history (shared with the
## tech graph); File > Save writes them to data/ in the existing layout.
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


func setup(r, h) -> void:
	repo = r
	history = h


func _ready() -> void:
	add_theme_constant_override("separation", 0)
	var tab_bg := PanelContainer.new()
	tab_bg.add_theme_stylebox_override("panel", ETheme.box(Color("#1f2125"), 0, ETheme.BORDER, 0, 8, 0))
	add_child(tab_bg)
	_tabs = TabBar.new()
	_tabs.tab_alignment = TabBar.ALIGNMENT_LEFT
	for t: Array in TYPES:
		_tabs.add_tab(t[1], Icons.get_icon(t[2], 16))
	_tabs.tab_changed.connect(func(i: int) -> void: _set_type(TYPES[i][0]))
	tab_bg.add_child(_tabs)
	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(split)
	split.add_child(_build_table())
	var right := HSplitContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(right)
	right.add_child(_build_form())
	var bal_dock := W.dock(340)
	var bal_scroll := ScrollContainer.new()
	bal_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	bal_dock.add_child(bal_scroll)
	_balance = BalancePanel.new()
	_balance.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_balance.setup(repo)
	bal_scroll.add_child(_balance)
	right.add_child(bal_dock)
	_built = true
	_refresh_factions()
	refresh()


func _build_table() -> Control:
	var dock := W.dock(470)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	dock.add_child(v)
	var tools := HBoxContainer.new()
	v.add_child(tools)
	_search = LineEdit.new()
	_search.placeholder_text = "Search id, name or tag…  (Ctrl+F)"
	_search.right_icon = Icons.get_icon("search", 16, ETheme.TEXT_DIM)
	_search.clear_button_enabled = true
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.text_changed.connect(func(_t: String) -> void: _refresh_table())
	tools.add_child(_search)
	_faction = OptionButton.new()
	_faction.tooltip_text = "Filter by faction"
	_faction.item_selected.connect(func(_i: int) -> void: _refresh_table())
	tools.add_child(_faction)
	var actions := HBoxContainer.new()
	v.add_child(actions)
	var add := Button.new()
	add.text = "New"
	add.icon = Icons.get_icon("add", 16, ETheme.ACCENT)
	add.tooltip_text = "Create a new record of this type from a valid template"
	add.pressed.connect(add_record)
	actions.add_child(add)
	var dup := Button.new()
	dup.text = "Duplicate"
	dup.icon = Icons.get_icon("duplicate", 16)
	dup.tooltip_text = "Copy the selected record under a new id  (Ctrl+D)"
	dup.pressed.connect(duplicate_current)
	actions.add_child(dup)
	var del := Button.new()
	del.text = "Delete"
	del.icon = Icons.get_icon("delete", 16, ETheme.ERROR)
	del.tooltip_text = "Delete the selected record (asks first if anything uses it)"
	del.pressed.connect(delete_current)
	actions.add_child(del)
	_tree = Tree.new()
	_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tree.hide_root = true
	_tree.column_titles_visible = true
	_tree.select_mode = Tree.SELECT_ROW
	_tree.scroll_horizontal_enabled = false
	_tree.item_selected.connect(func() -> void:
		var it := _tree.get_selected()
		if it != null:
			_select(str(it.get_metadata(0))))
	_tree.column_title_clicked.connect(func(col: int, _b: int) -> void:
		_sort_desc = not _sort_desc if col == _sort_col else col > 1
		_sort_col = col
		_refresh_table())
	v.add_child(_tree)
	return dock


func _build_form() -> Control:
	var wrap := VBoxContainer.new()
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrap.add_theme_constant_override("separation", 0)
	var head := PanelContainer.new()
	head.add_theme_stylebox_override("panel", ETheme.box(Color("#202328"), 0, ETheme.BORDER, 0, 18, 12))
	wrap.add_child(head)
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 2)
	head.add_child(hv)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 22)
	hv.add_child(_title)
	_subtitle = W.dim_label("")
	hv.add_child(_subtitle)
	_banner = PanelContainer.new()
	_banner_label = Label.new()
	_banner_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_banner.add_child(_banner_label)
	hv.add_child(_banner)
	_form_scroll = ScrollContainer.new()
	_form_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_form_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	wrap.add_child(_form_scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 24)
	_form_scroll.add_child(margin)
	_form = SchemaForm.new()
	_form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_form.setup(repo, repo.schema)
	_form.edited.connect(_on_form_edited)
	_form.rename_requested.connect(_rename)
	margin.add_child(_form)
	return wrap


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


# --- Edits (all undoable) ---

func _apply(t: String, id: String, data: Dictionary) -> void:
	repo.set_record(t, id, data)
	current_type = t
	if not data.is_empty():
		current_id = id
	refresh()
	title_changed.emit()


func _on_form_edited(new_data: Dictionary, label: String, merge_key: String) -> void:
	var t := current_type
	var id := current_id
	var old: Dictionary = repo.get_data(t, id).duplicate(true)
	_apply(t, id, new_data)
	history.push("%s: %s" % [id, label], _apply.bind(t, id, old), _apply.bind(t, id, new_data.duplicate(true)), merge_key)


## Snapshot-based multi-record edit (rename, delete): undo restores every
## record touched.
func _multi_edit(label: String, changes: Dictionary, select_after: String) -> void:
	# changes: "type/id" -> new data ({} = delete)
	var before := {}
	for key: String in changes:
		var parts := key.split("/")
		before[key] = repo.get_data(parts[0], parts[1]).duplicate(true)
	var t := current_type
	var apply := func(records: Dictionary, sel: String) -> void:
		for key: String in records:
			var parts := key.split("/")
			repo.set_record(parts[0], parts[1], records[key])
		current_type = t
		current_id = sel
		refresh()
		title_changed.emit()
	var prev_id := current_id
	apply.call(changes, select_after)
	history.push(label, apply.bind(before, prev_id), apply.bind(changes, select_after))


func _rename(new_id: String) -> void:
	var old_id := current_id
	if new_id == old_id:
		return
	if RegEx.create_from_string(ID_RE).search(new_id) == null:
		status.emit("Ids are lowercase snake_case: letters, digits and _, starting with a letter")
		refresh()
		return
	if repo.unique_id(new_id) != new_id:
		status.emit("Id '%s' is already used" % new_id)
		refresh()
		return
	var changes := {}
	var d: Dictionary = repo.get_data(current_type, old_id).duplicate(true)
	d["id"] = new_id
	changes["%s/%s" % [current_type, old_id]] = {}
	changes["%s/%s" % [current_type, new_id]] = d
	var n := 0
	for t: String in repo.REFS:
		for rid: String in repo.ids(t):
			var rd: Dictionary = repo.get_data(t, rid)
			var changed := false
			var nd := rd.duplicate(true)
			for field: String in repo.REFS[t]:
				if not repo.REFS[t][field].has(current_type):
					continue
				var v: Variant = nd.get(field)
				if v is String and v == old_id:
					nd[field] = new_id
					changed = true
				elif v is Array and (v as Array).has(old_id):
					nd[field] = (v as Array).map(func(x: Variant) -> Variant: return new_id if x == old_id else x)
					changed = true
			if changed:
				var key := "%s/%s" % [t, rid]
				if key == "%s/%s" % [current_type, old_id]:
					continue
				changes[key] = nd
				n += 1
	_multi_edit("Rename %s → %s" % [old_id, new_id], changes, new_id)
	status.emit("Renamed %s to %s and updated %d reference(s)" % [old_id, new_id, n])


func add_record() -> void:
	var fac: String = _faction.get_item_metadata(_faction.selected) if _faction.selected > 0 else repo.ids("faction")[0]
	var prefix := {"unit": fac.trim_suffix("s") + "_new_unit", "building": fac.trim_suffix("s") + "_new_building",
		"mutation": "mut_new", "hero": "hero_new", "ability": "new_ability"}
	var id: String = repo.unique_id(prefix[current_type])
	var d: Dictionary = repo.template(current_type, id, fac)
	_multi_edit("New %s %s" % [current_type, id], {"%s/%s" % [current_type, id]: d}, id)
	status.emit("Created %s. Rename it in the Id field." % id)


func duplicate_current() -> void:
	if current_id.is_empty():
		return
	var id: String = repo.unique_id(current_id + "_copy")
	var d: Dictionary = repo.get_data(current_type, current_id).duplicate(true)
	d["id"] = id
	if d.has("name"):
		d["name"] = "%s (copy)" % d["name"]
	_multi_edit("Duplicate %s" % current_id, {"%s/%s" % [current_type, id]: d}, id)
	status.emit("Duplicated as %s" % id)


func delete_current() -> void:
	if current_id.is_empty():
		return
	var refs: Array[String] = repo.references_to(current_id)
	var id := current_id
	var do_delete := func() -> void:
		var ids: Array[String] = repo.ids(current_type)
		var next := ""
		var i := ids.find(id)
		if ids.size() > 1:
			next = ids[i + 1] if i + 1 < ids.size() else ids[i - 1]
		_multi_edit("Delete %s" % id, {"%s/%s" % [current_type, id]: {}}, next)
		status.emit("Deleted %s%s. Ctrl+Z brings it back." % [id, "" if refs.is_empty() else " (%d reference(s) now dangle)" % refs.size()])
	if refs.is_empty():
		do_delete.call()
		return
	var dlg := ConfirmationDialog.new()
	dlg.title = "Delete %s?" % id
	dlg.dialog_text = "%s is used by:\n  %s\n\nThose references will show as errors until you fix them." % [id, "\n  ".join(PackedStringArray(refs.slice(0, 8)))]
	dlg.ok_button_text = "Delete anyway"
	dlg.confirmed.connect(func() -> void:
		do_delete.call()
		dlg.queue_free())
	dlg.canceled.connect(dlg.queue_free)
	add_child(dlg)
	dlg.popup_centered()


func _shortcut_input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed:
		return
	if event.ctrl_pressed and event.keycode == KEY_F:
		_search.grab_focus()
		_search.select_all()
		get_viewport().set_input_as_handled()
