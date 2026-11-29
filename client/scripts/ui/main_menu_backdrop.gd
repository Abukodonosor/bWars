## The main menu's full-screen background, opaque and always drawn: an
## opaque base colour, then either the player's own art (menu_bg, cover
## scaled, under a dark readability gradient) or the procedural night:
## a teal-black sky with a warm amber glow low in the centre and a faint
## green-violet radiation haze rising where the mutagen crystal glows,
## a vignette, then the silhouette scenery (main_menu_scenery.gd).
## The sky is computed once into a small ImageTexture and stretched with
## linear filtering: no shader, so it renders on every renderer.
extends Control

const Art = preload("res://scripts/ui/main_menu_art.gd")
const Scenery = preload("res://scripts/ui/main_menu_scenery.gd")

const BASE := Color("05090a")
const SKY_W := 256
const SKY_H := 144
const TOP := Color("0a1416")
const CORNER := Color("020405")
const AMBER := Color("8a4f16")
const GREEN := Color("3fae6a")
const VIOLET := Color("7a4fc0")

## True when the player's own background art is shown.
var user_art := false


func _ready() -> void:
	name = "Backdrop"
	# In the tree already: the offsets must follow too, or the size stays 0.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var base := ColorRect.new()
	base.color = BASE
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(base)
	var art := Art.texture("menu_bg")
	user_art = art != null
	if user_art:
		add_child(Art.cover(art))
		add_child(_stretched(_readability()))
	else:
		add_child(_stretched(sky()))
		add_child(Scenery.new())


static func _stretched(tex: Texture2D) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return r


## The procedural sky, vignette included (about 37k pixels, once).
static func sky() -> ImageTexture:
	var img := Image.create(SKY_W, SKY_H, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for y in SKY_H:
		var v := float(y) / (SKY_H - 1)
		var row := TOP.lerp(CORNER, 0.35).lerp(TOP, v * 0.6)
		for x in SKY_W:
			var u := float(x) / (SKY_W - 1)
			var c := row
			# Warm glow low in the centre, like a distant fire.
			var d := Vector2((u - 0.5) / 0.42, (v - 0.98) / 0.5).length()
			c = c.lerp(AMBER, 0.62 * exp(-d * d * 1.6))
			# Radiation haze: a column from the bottom centre, widening and
			# fading as it rises, green low and violet high.
			var rise := 1.0 - v
			var col := absf(u - 0.5) / (0.07 + 0.22 * rise)
			var haze := exp(-col * col) * exp(-rise * 2.6) * 0.32
			c = c.lerp(GREEN.lerp(VIOLET, clampf(rise * 1.8, 0.0, 1.0)), haze)
			# Vignette: dark corners, a lighter middle.
			var e := Vector2((u - 0.5) * 1.25, (v - 0.55) * 1.1).length()
			c = c.lerp(CORNER, clampf(e * e * 1.35, 0.0, 0.92))
			# Faint noise against banding once stretched.
			var n := rng.randf_range(-0.006, 0.006)
			img.set_pixel(x, y, Color(c.r + n, c.g + n, c.b + n))
	return ImageTexture.create_from_image(img)


## Darker at the left (title and buttons) and at the bottom (tips), clear
## elsewhere, so user art stays readable without being drowned.
static func _readability() -> ImageTexture:
	var img := Image.create(64, 36, false, Image.FORMAT_RGBA8)
	for y in 36:
		for x in 64:
			var u := x / 63.0
			var v := y / 35.0
			var a := 0.72 * (1.0 - smoothstep(0.0, 0.62, u)) + 0.55 * smoothstep(0.7, 1.0, v)
			var e := Vector2(u - 0.5, v - 0.5).length()
			a += 0.4 * smoothstep(0.35, 0.75, e)
			img.set_pixel(x, y, Color(0.01, 0.02, 0.025, clampf(a, 0.15, 0.9)))
	return ImageTexture.create_from_image(img)
