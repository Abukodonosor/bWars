// Soft radial ground shadow. Flyers hover too high for real shadows to
// anchor them visually, and it is far cheaper than shadow maps for crowds.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;

uniform float opacity : hint_range(0.0, 1.0) = 0.45;
uniform float softness : hint_range(0.01, 1.0) = 0.6;

void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	ALBEDO = vec3(0.0);
	ALPHA = opacity * (1.0 - smoothstep(1.0 - softness, 1.0, d));
}
