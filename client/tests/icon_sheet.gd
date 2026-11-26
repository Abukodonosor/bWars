## Renders every icon in assets/icons/manifest.json into one PNG contact sheet
## (headless: no window). Used to review the generated set as an image.
##   godot --headless --path client -s res://tests/icon_sheet.gd -- <out.png> [px] [kinds,comma] [state|minimap]
extends SceneTree


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://icons_sheet.png"
	var px := int(args[1]) if args.size() > 1 else 96
	var kinds: Array = args[2].split(",") if args.size() > 2 and args[2] != "all" else []
	var variant := args[3] if args.size() > 3 else "normal"
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/icons/manifest.json"))
	var ids: Array = []
	for id: String in manifest["icons"]:
		var entry: Dictionary = manifest["icons"][id]
		if not kinds.is_empty() and not kinds.has(entry["kind"]):
			continue
		if variant == "minimap" and not entry.has("minimap"):
			continue
		if variant not in ["normal", "minimap"] and not entry["states"].has(variant):
			continue
		ids.append(id)
	var cols := 10
	var gap := 6
	var rows := ceili(ids.size() / float(cols))
	var sheet := Image.create(cols * (px + gap) + gap, rows * (px + gap) + gap, false, Image.FORMAT_RGBA8)
	sheet.fill(Color("1a1510"))
	for i in ids.size():
		var e: Dictionary = manifest["icons"][ids[i]]
		var file: String = e["file"] if variant == "normal" else (e["minimap"] if variant == "minimap" else e["states"][variant])
		var svg := FileAccess.get_file_as_string("res://assets/icons/" + file)
		var img := Image.new()
		var err := img.load_svg_from_string(svg, px / (32.0 if variant == "minimap" else 128.0))
		if err != OK:
			push_error("bad svg " + ids[i])
			continue
		img.convert(Image.FORMAT_RGBA8)
		sheet.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()),
			Vector2i(gap + (i % cols) * (px + gap), gap + (i / cols) * (px + gap)))
	sheet.save_png(out)
	print("sheet: %d icons -> %s" % [ids.size(), out])
	quit(0)
