## The main menu's user art slot (docs/MENU_ART.md): optional images in
## res://assets/ui/ named menu_bg, menu_logo and menu_hero (.png, .jpg or
## .webp). They are read straight from disk with Image.load_from_file, so
## dropping a file in is enough: no import step, no scene change. Missing
## files return null and the menu falls back to its procedural look.
extends RefCounted

const DIR := "res://assets/ui/"
const EXTS := ["png", "jpg", "jpeg", "webp"]


## The image named `base` (no extension) as a texture, or null.
static func texture(base: String) -> Texture2D:
	for ext: String in EXTS:
		var path := DIR + base + "." + ext
		if not FileAccess.file_exists(path):
			continue
		var img := Image.load_from_file(path)
		if img != null and not img.is_empty():
			img.generate_mipmaps()
			return ImageTexture.create_from_image(img)
		push_warning("menu art: could not read %s" % path)
	return null


## A full-rect TextureRect that covers its parent: aspect kept, centred,
## the overflow cropped.
static func cover(tex: Texture2D) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return r


## The optional hero picture on the right: 80 percent of the window height,
## aspect kept, with a soft offset shadow and a dark pool at its feet.
static func hero(tex: Texture2D) -> Control:
	var box := Control.new()
	box.name = "Hero"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.anchor_left = 0.5
	box.anchor_right = 0.97
	box.anchor_top = 0.1
	box.anchor_bottom = 0.9
	var pool := TextureRect.new()
	pool.texture = soft_dot(Color(0, 0, 0, 0.55))
	pool.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pool.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pool.anchor_left = 0.15
	pool.anchor_right = 0.85
	pool.anchor_top = 0.9
	pool.anchor_bottom = 1.04
	box.add_child(pool)
	for shadow: bool in [true, false]:
		var r := TextureRect.new()
		r.texture = tex
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		if shadow:
			r.modulate = Color(0, 0, 0, 0.45)
			r.offset_left = 14
			r.offset_right = 14
			r.offset_top = 10
			r.offset_bottom = 10
		box.add_child(r)
	return box


## A soft round dot in `c`, transparent at the rim (glows and shadows).
static func soft_dot(c: Color, side: int = 64) -> Texture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	g.colors = PackedColorArray([c, Color(c, c.a * 0.5), Color(c, 0.0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = side
	t.height = side
	return t
