## Data editor module: a tab per data type, a sortable table of records, a
## form generated from schema/ with inline errors, and a live balance preview.
## Edits go to the shared DataRepo and the data history (shared with the
## tech graph); File > Save writes them to data/ in the existing layout.
extends "data_editor_base.gd"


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
