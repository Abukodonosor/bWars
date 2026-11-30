## The selection inspector of map_editor.gd (split out to keep files short).
## map_editor.gd extends this.
extends "map_editor_tools.gd"


# --- Inspector ---

func _rebuild_inspector() -> void:
	_rebuilding_inspector = true
	for c in _inspector.get_children():
		c.queue_free()
	var sel := doc.selection
	if sel.is_empty():
		_inspector.add_child(W.dim_label("Nothing selected.\nClick an object in the view, or drag a box around several."))
		_rebuilding_inspector = false
		return
	if sel.size() > 1:
		var counts := {}
		for sid in sel:
			var k := doc.kind_of(sid).replace("_", " ")
			counts[k] = counts.get(k, 0) + 1
		var parts: PackedStringArray = []
		for k: String in counts:
			parts.append("%d %s" % [counts[k], k])
		_inspector.add_child(_header("layout", "%d objects" % sel.size(), ", ".join(parts)))
		_inspector.add_child(_delete_button())
		_rebuilding_inspector = false
		return
	var sid := sel[0]
	var o := doc.object(sid)
	var kind := doc.kind_of(sid)
	match kind:
		"start_locations":
			var p := int(o["player"])
			_inspector.add_child(_header("start", "Player %d start" % (p + 1), "Start location", ETheme.player_color(p)))
			var factions: Array = ["Player's choice"]
			if repo != null:
				factions.append_array(repo.ids("faction"))
			var cur: int = factions.find(o.get("faction", "Player's choice"))
			var opt := W.option(factions, maxi(cur, 0))
			opt.item_selected.connect(func(i: int) -> void:
				doc.edit("Set start faction", func() -> void:
					doc.set_field(sid, "faction", null if i == 0 else factions[i])))
			W.row(_inspector, "Faction", opt, "Fix this slot's faction, or leave it to the player")
		"units":
			var d: Dictionary = repo.get_data("unit", str(o["unit"])) if repo else {}
			_inspector.add_child(_header("unit", str(d.get("name", o["unit"])), "Unit #%d · %s" % [sid, o["unit"]],
				ETheme.player_color(int(o.get("owner", -1)))))
			_id_option("Unit", sid, "unit", repo.ids("unit") if repo else [])
			if not o.has("camp"):
				_owner_option(sid)
			else:
				W.row(_inspector, "Camp", _link_label("Creep camp #%d" % o["camp"], int(o["camp"])))
		"buildings":
			var d: Dictionary = repo.get_data("building", str(o["building"])) if repo else {}
			_inspector.add_child(_header("tunnel" if d.has("tunnel") else "building", str(d.get("name", o["building"])),
				"Building #%d · %s" % [sid, o["building"]], ETheme.player_color(int(o.get("owner", -1)))))
			_id_option("Building", sid, "building", repo.ids("building") if repo else [])
			_owner_option(sid)
			if o.has("camp"):
				W.row(_inspector, "Camp", _link_label("Creep camp #%d" % o["camp"], int(o["camp"])))
			if o.has("linked_to"):
				var row := HBoxContainer.new()
				row.add_child(_link_label("Tunnel %d → #%d" % [o.get("tunnel_id", 0), o["linked_to"]], int(o["linked_to"])))
				var unlink := W.icon_button("close", "Unlink this tunnel pair")
				unlink.pressed.connect(func() -> void:
					doc.edit("Unlink tunnel", func() -> void:
						var other := doc.object(int(o["linked_to"]))
						for e in [o, other]:
							e.erase("linked_to")
							e.erase("tunnel_id")
						doc.map_changed.emit("objects", Rect2i())))
				row.add_child(unlink)
				W.row(_inspector, "Linked to", row)
			elif d.has("tunnel"):
				_inspector.add_child(W.dim_label("Unlinked entrance. Select two entrances and press L to link them."))
		"resources":
			_inspector.add_child(_header("resource", "%s node" % str(o["resource"]).capitalize(), "Resource #%d" % sid,
				ETheme.INFO if o["resource"] == "minerals" else Color("#e06a3a")))
			var kinds := ["food", "minerals"]
			_choice("Resource", sid, "resource", kinds)
			_number("Amount", sid, "amount", 1, 100000, 100, true)
		"creep_camps":
			_inspector.add_child(_header("camp", str(o.get("name", "Creep camp")), "Creep camp #%d" % sid,
				preload("object_visuals.gd").CAMP_COLORS[clampi(int(o.get("level", 1)) - 1, 0, 2)]))
			_text("Name", sid, "name")
			_choice("Difficulty", sid, "difficulty", CAMP_DIFFICULTY.keys())
			_number("Hero level", sid, "hero_level", 1, 10, 1, true)
			_number("Guard radius", sid, "guard_radius", 1, 40, 0.5)
			_number("Leash radius", sid, "leash_radius", 1, 60, 0.5)
			_number("Respawn", sid, "respawn", 0, 900, 10, false, " s")
			var hunt := CheckBox.new()
			hunt.text = "Hunts stragglers and workers"
			hunt.button_pressed = bool(o.get("hunt", false))
			hunt.toggled.connect(func(on: bool) -> void:
				doc.edit("Set camp hunt", func() -> void: doc.set_field(sid, "hunt", true if on else null)))
			_inspector.add_child(hunt)
			if o.has("patrol"):
				_inspector.add_child(W.dim_label("Roams a %d-waypoint patrol loop (edit in the map file or the generator)." % (o["patrol"] as Array).size()))
			_number("Level", sid, "level", 1, 3, 1, true)
			var members: PackedStringArray = []
			for u in doc.map.units:
				if u.get("camp") == sid:
					members.append(str(u["unit"]))
			_inspector.add_child(W.dim_label("Creeps: %s" % (", ".join(members) if not members.is_empty() else "none yet. Place neutral units inside the ring.")))
		"doodads":
			_inspector.add_child(_header("doodad", str(o["doodad"]).capitalize(), "Doodad #%d" % sid))
			var kinds: Array = []
			for dd: Array in DOODADS:
				kinds.append(dd[0])
			_choice("Type", sid, "doodad", kinds)
			_number("Scale", sid, "scale", 0.1, 10, 0.1)
			var block := CheckBox.new()
			block.text = "Blocks ground pathing"
			block.button_pressed = bool(o.get("blocking", false))
			block.toggled.connect(func(on: bool) -> void:
				doc.edit("Toggle blocking", func() -> void: doc.set_field(sid, "blocking", true if on else null)))
			_inspector.add_child(block)
		"regions":
			_inspector.add_child(_header("region", str(o["name"]), "Region #%d" % sid, Color("#5aa8ff")))
			_text("Name", sid, "name")
			_number("Width", sid, "w", 0.5, 512, 0.5)
			_number("Height", sid, "h", 0.5, 512, 0.5)
	_number("X", sid, "x", 0, doc.map.world_size().x, 0.05)
	_number("Y", sid, "y", 0, doc.map.world_size().y, 0.05)
	if kind in ["units", "buildings", "doodads"]:
		_number("Facing", sid, "facing", 0, 359, 1, false, "°")
	_inspector.add_child(_delete_button())
	_rebuilding_inspector = false


func _header(icon: String, title: String, sub: String, color: Color = ETheme.TEXT) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	var ic := TextureRect.new()
	ic.texture = Icons.get_icon(icon, 28, color)
	ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	h.add_child(ic)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	var t := Label.new()
	t.text = title
	t.add_theme_font_size_override("font_size", 16)
	t.clip_text = true
	v.add_child(t)
	v.add_child(W.dim_label(sub))
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	return h


func _delete_button() -> Button:
	var b := Button.new()
	b.text = "Delete"
	b.icon = Icons.get_icon("delete", 16, ETheme.ERROR)
	b.tooltip_text = "Delete the selection  (Del)"
	b.pressed.connect(delete_selection)
	return b


func _link_label(text: String, target: int) -> LinkButton:
	var l := LinkButton.new()
	l.text = text
	l.underline = LinkButton.UNDERLINE_MODE_ON_HOVER
	l.add_theme_color_override("font_color", ETheme.ACCENT)
	l.pressed.connect(func() -> void:
		doc.set_selection([target])
		var o := doc.object(target)
		if not o.is_empty():
			view.focus_on(Vector2(o["x"], o["y"])))
	return l


func _number(label: String, sid: int, key: String, lo: float, hi: float, step: float, integer: bool = false, suffix: String = "") -> void:
	var o := doc.object(sid)
	var s := W.spin(lo, hi, step, float(o.get(key, lo)), suffix)
	s.rounded = integer
	s.value_changed.connect(func(x: float) -> void:
		if _rebuilding_inspector:
			return
		var value: Variant = int(x) if integer else snappedf(x, step)
		var change := func() -> void:
			if key == "x" or key == "y":
				var cur := doc.object(sid)
				var p := Vector2(cur["x"], cur["y"])
				if key == "x":
					p.x = x
				else:
					p.y = x
				doc.move_object(sid, p)
			else:
				doc.set_field(sid, key, value)
		doc.edit("Set %s" % label.to_lower(), change, "inspector/%d/%s" % [sid, key]))
	s.get_line_edit().focus_exited.connect(doc.history.break_merge)
	W.row(_inspector, label, s)


func _text(label: String, sid: int, key: String) -> void:
	var e := LineEdit.new()
	e.text = str(doc.object(sid).get(key, ""))
	var apply := func() -> void:
		if e.text != str(doc.object(sid).get(key, "")) and not e.text.strip_edges().is_empty():
			doc.edit("Rename", func() -> void: doc.set_field(sid, key, e.text.strip_edges()))
	e.text_submitted.connect(func(_t: String) -> void: apply.call())
	e.focus_exited.connect(apply)
	W.row(_inspector, label, e)


func _choice(label: String, sid: int, key: String, options: Array) -> void:
	var o := doc.object(sid)
	var opt := W.option(options, maxi(options.find(o.get(key)), 0))
	opt.item_selected.connect(func(i: int) -> void:
		doc.edit("Set %s" % label.to_lower(), func() -> void: doc.set_field(sid, key, options[i])))
	W.row(_inspector, label, opt)


## Like _choice, but lists records by display name (id in the tooltip).
func _id_option(label: String, sid: int, key: String, ids: Array) -> void:
	var o := doc.object(sid)
	var opt := OptionButton.new()
	var data_type := "unit" if key == "unit" else "building"
	for id: String in ids:
		opt.add_item(str(repo.get_data(data_type, id).get("name", id)))
		opt.set_item_tooltip(opt.item_count - 1, id)
	opt.select(maxi(ids.find(o.get(key)), 0))
	opt.tooltip_text = str(o.get(key))
	opt.item_selected.connect(func(i: int) -> void:
		doc.edit("Set %s" % label.to_lower(), func() -> void: doc.set_field(sid, key, ids[i])))
	W.row(_inspector, label, opt)


func _owner_option(sid: int) -> void:
	var o := doc.object(sid)
	var opt := OptionButton.new()
	opt.add_icon_item(Icons.swatch(14, ETheme.NEUTRAL_COLOR), "Neutral")
	for p in doc.map.players:
		opt.add_icon_item(Icons.swatch(14, ETheme.player_color(p)), "Player %d" % (p + 1))
	opt.select(clampi(int(o.get("owner", -1)) + 1, 0, opt.item_count - 1))
	opt.item_selected.connect(func(i: int) -> void:
		doc.edit("Set owner", func() -> void: doc.set_field(sid, "owner", i - 1)))
	W.row(_inspector, "Owner", opt)
