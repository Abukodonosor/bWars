// Vertical light column / strand on an open cylinder: bright view-facing
// core, soft edges, scrolling streaks up the length (UV.y).
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec4 color : source_color = vec4(1.0);
uniform float fade = 1.0;
uniform float scroll = 1.5;
uniform float streaks = 6.0;
// Fade toward the far end (UV.y = 0 top).
uniform float taper = 1.0;

void fragment() {
	// Brightest where the surface faces the camera: reads as a soft solid
	// column from any angle (both faces are drawn).
	float core = pow(abs(dot(NORMAL, VIEW)), 1.5);
	float lines = 0.6 + 0.4 * sin((UV.y * streaks + TIME * scroll) * 6.2832 + UV.x * 12.0);
	float along = mix(1.0, UV.y, taper);
	ALBEDO = color.rgb * (1.0 + core);
	ALPHA = clamp(color.a * fade * (0.35 + 0.65 * core) * lines * along, 0.0, 1.0);
}
