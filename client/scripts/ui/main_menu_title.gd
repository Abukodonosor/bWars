## The big BUG WARS title, custom drawn: a warm pulsing glow, a thick dark
## outline, a bronze bevel offset below, then the face in a metallic gold
## gradient with a slow diagonal sheen (canvas shader on this control; it
## recolours only the white face pass, the other passes keep their
## colours). The font size follows the control's width, so it fits any
## window. No art files: the theme font, emboldened.
extends Control

const SHADER := "shader_type canvas_item;
uniform float top = 0.0;
uniform float height = 100.0;
uniform float width = 600.0;
varying vec2 local;
void vertex() { local = VERTEX; }
void fragment() {
	if (min(COLOR.r, min(COLOR.g, COLOR.b)) > 0.98) {
		float t = clamp((local.y - top) / height, 0.0, 1.0);
		vec3 hi = vec3(1.0, 0.96, 0.78);
		vec3 gold = vec3(1.0, 0.8, 0.33);
		vec3 deep = vec3(0.6, 0.38, 0.09);
		vec3 warm = vec3(0.95, 0.66, 0.22);
		vec3 c = t < 0.45 ? mix(hi, gold, t / 0.45) : (t < 0.58 ? mix(gold, deep, (t - 0.45) / 0.13)
			: mix(warm, hi * 0.95, (t - 0.58) / 0.42));
		float band = fract(TIME * 0.08) * 1.6 - 0.3;
		float d = abs(local.x / width - band - (local.y - top) / height * 0.25);
		c += vec3(0.35, 0.3, 0.18) * smoothstep(0.06, 0.0, d);
		COLOR.rgb = c;
	}
}"
const OUTLINE := Color(0.07, 0.035, 0.0)
const BEVEL := Color(0.34, 0.19, 0.04)
const GLOW := Color(1.0, 0.62, 0.18)

@export var text := "BUG WARS"
@export var max_size := 150
var _font: FontVariation
var _time := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(420, 120)
	_font = FontVariation.new()
	_font.base_font = get_theme_default_font()
	_font.variation_embolden = 0.9
	_font.spacing_glyph = 6
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADER
	mat.shader = sh
	material = mat
	resized.connect(queue_redraw)


func _process(delta: float) -> void:
	_time += delta
	if is_visible_in_tree():
		queue_redraw()


func font_size() -> int:
	var at100 := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 100).x
	var fit := int(100.0 * size.x * 0.94 / maxf(at100, 1.0))
	return clampi(mini(fit, int(size.y * 0.9)), 40, max_size)


func _draw() -> void:
	var fs := font_size()
	var tw := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var asc := _font.get_ascent(fs)
	var base := Vector2((size.x - tw) / 2.0, (size.y + asc * 0.72) / 2.0)
	var top := base.y - asc * 0.78
	var mat := material as ShaderMaterial
	mat.set_shader_parameter("top", top)
	mat.set_shader_parameter("height", asc * 0.8)
	mat.set_shader_parameter("width", size.x)
	var pulse := 0.75 + 0.25 * sin(_time * 1.3)
	for k in 10:
		var a := TAU * k / 10.0
		_font.draw_string(get_canvas_item(), base + Vector2(cos(a), sin(a)) * fs * 0.07, text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(GLOW, 0.05 * pulse))
	_font.draw_string_outline(get_canvas_item(), base + Vector2(0, fs * 0.05), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
		maxi(8, fs / 7), Color(0, 0, 0, 0.55))
	_font.draw_string_outline(get_canvas_item(), base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(6, fs / 9), OUTLINE)
	_font.draw_string(get_canvas_item(), base + Vector2(0, maxf(2.0, fs * 0.035)), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, fs, BEVEL)
	_font.draw_string(get_canvas_item(), base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
