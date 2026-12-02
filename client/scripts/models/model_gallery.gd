## Model gallery: ONE model at a time on a turntable under key/fill/rim
## lights, with a list to pick from. Only the shown model is built (the
## registry loads its script lazily), so browsing never loads the roster.
##
## Run:   godot --path client res://scenes/model_gallery.tscn
## Keys:  Right/N next, Left/P previous, Space turntable on/off, wheel zoom
##        W walk, I idle, A melee attack, R ranged attack, H hit, K die,
##        C construction stage (scaffold/growing/done), D damage (0/40/80%),
##        T cycle team colour
## Screenshot mode (after `--`):
##   --only <id[@species]> | --index <n>   model to show (default: first)
##   --shot <file.png>    save a PNG after the warm-up frames, then quit
##   --sheet <dir>        save every model one after another, then quit
##   --frames <n>         warm-up frames before each shot (default 60)
##   --time <seconds>     advance animations by this much before the shot
##   --angle <deg>        turn the model (default 3/4 front)
##   --action walk|melee|ranged|hit|die   pose to capture
##   --stage <0..1>       construction progress (buildings)
##   --damage <0..1>      damage (buildings)
## Headless runs (CI smoke) build each model once and quit.
extends "res://scripts/models/model_gallery/gallery_base.gd"


func _ready() -> void:
	_args = _parse_args(OS.get_cmdline_user_args())
	_entries = Registry.all_ids()
	_entries.append_array(SPECIES_ENTRIES)
	_setup_stage()
	if DisplayServer.get_name() == "headless":
		for i in _entries.size():
			_show(i)
		print("[gallery] built %d models one at a time headless, quitting" % _entries.size())
		get_tree().quit.call_deferred(0)
		return
	_build_ui()
	var start := 0
	if _args.has("only"):
		start = maxi(_entries.find(str(_args.only)), 0)
		if not _entries.has(str(_args.only)):
			_entries.append(str(_args.only))
			start = _entries.size() - 1
	elif _args.has("index"):
		start = clampi(int(_args.index), 0, _entries.size() - 1)
	if _args.has("sheet"):
		_sheet_dir = str(_args.sheet)
		_spin = false
	elif _args.has("shot"):
		_spin = false
	_show(start)
	if _args.has("shot") or _sheet_dir != "":
		_prepare_shot()


func _process(delta: float) -> void:
	_advance(delta)
	if _frames_left > 0:
		_frames_left -= 1
		if _frames_left == 0:
			_take_shot()


func _advance(delta: float) -> void:
	if _spin and _table:
		_table.rotate_y(TURN_SPEED * delta)
	var rig := _rig()
	if rig != null and rig.get("move_speed") != null:
		rig.set("move_speed", 1.0 * rig.scale.x if _walk else 0.0)


# --- actions ---

func _act(action: String) -> void:
	var rig := _rig()
	if rig == null:
		return
	match action:
		"walk":
			_walk = not _walk
		"idle":
			_walk = false
		"melee", "ranged":
			if rig.has_method("strike"):
				rig.call("set_windup", 1.0, action)
				get_tree().create_timer(0.35).timeout.connect(func() -> void:
					if is_instance_valid(rig):
						rig.call("strike", action))
		"hit":
			if rig.has_method("hit"):
				rig.call("hit", Vector3(1, 0, -1), 1.0)
		"die":
			if rig.has_method("die"):
				var t: float = rig.call("die")
				var keep := _index
				get_tree().create_timer(t + 0.3).timeout.connect(func() -> void:
					if _index == keep and _sheet_dir == "":
						_show(_index))
		"stage":
			if rig.has_method("set_construction"):
				_stage_i = (_stage_i + 1) % 3
				rig.call("set_construction", [0.15, 0.6, 1.0][_stage_i])
		"damage":
			if rig.has_method("set_damage"):
				_damage_i = (_damage_i + 1) % 3
				rig.call("set_damage", [0.0, 0.4, 0.8][_damage_i])
	_update_info()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_RIGHT, KEY_N, KEY_PAGEDOWN: _show(_index + 1)
			KEY_LEFT, KEY_P, KEY_PAGEUP: _show(_index - 1)
			KEY_SPACE: _spin = not _spin
			KEY_W: _act("walk")
			KEY_I: _act("idle")
			KEY_A: _act("melee")
			KEY_R: _act("ranged")
			KEY_H: _act("hit")
			KEY_K: _act("die")
			KEY_C: _act("stage")
			KEY_D: _act("damage")
			KEY_T:
				_team = (_team + 1) % TEAMS.size()
				if _model and _model.has_method("set_team_color"):
					_model.call("set_team_color", TEAMS[_team])
	elif event is InputEventMouseButton and event.pressed:
		var dir := camera.global_basis.z
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			camera.global_position -= dir * 0.6
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			camera.global_position += dir * 0.6


# --- UI ---

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(12, 12)
	panel.size = Vector2(250, 640)
	layer.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	var title := Label.new()
	title.text = "Models (%d)" % _entries.size()
	box.add_child(title)
	_list = ItemList.new()
	_list.custom_minimum_size = Vector2(240, 560)
	for e in _entries:
		_list.add_item(e)
	_list.item_selected.connect(func(i: int) -> void: _show(i))
	box.add_child(_list)
	_info = Label.new()
	_info.position = Vector2(280, 12)
	_info.add_theme_font_size_override("font_size", 18)
	_info.add_theme_constant_override("outline_size", 6)
	_info.add_theme_color_override("font_outline_color", Color.BLACK)
	layer.add_child(_info)
	if _args.has("shot") or _args.has("sheet"):
		panel.visible = false
		_info.visible = false


# --- screenshots ---

func _prepare_shot() -> void:
	var rig := _rig()
	if _args.has("stage") and rig != null and rig.has_method("set_construction"):
		rig.call("set_construction", float(_args.stage))
	if _args.has("damage") and rig != null and rig.has_method("set_damage"):
		rig.call("set_damage", float(_args.damage))
	var action := str(_args.get("action", ""))
	if action == "walk":
		_walk = true
	elif action != "":
		_act(action)
	var t := float(_args.get("time", "0"))
	if t > 0.0 and rig != null and rig.has_method("_pose"):
		_advance(0.0)
		var left := t
		while left > 0.0:
			rig.call("_pose", minf(left, 1.0 / 60.0))
			left -= 1.0 / 60.0
	_frames_left = int(_args.get("frames", "60"))


func _take_shot() -> void:
	var img := get_viewport().get_texture().get_image()
	var path: String = _sheet_dir.path_join("%02d_%s.png" % [_index, _entries[_index].replace("@", "_")]) \
			if _sheet_dir != "" else str(_args.shot)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var err := img.save_png(path)
	print("[gallery] saved %s (%s)" % [path, error_string(err)])
	if _sheet_dir != "" and _index < _entries.size() - 1:
		_show(_index + 1)
		_prepare_shot()
		return
	get_tree().quit(0 if err == OK else 1)
